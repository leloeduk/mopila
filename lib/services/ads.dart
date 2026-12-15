import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../app_state.dart';
import 'auth.dart';

/// An ad a player puts on the city billboards: a name, a slogan, a contact
/// (phone, WhatsApp...) and, if they want, a picture.
class UserAd {
  UserAd({
    this.id = '',
    required this.uid,
    required this.title,
    required this.line,
    required this.contact,
    required this.bg,
    required this.fg,
    this.image,
    this.status = 'pending',
    this.createdAt,
    this.paidUntil,
  });

  /// Price of one day on the road billboards (the server decides the
  /// amount actually charged: functions/src/openpay.js, plan "ad_day").
  static const pricePerDay = 500;

  /// End of the paid period: the ad is on the road until then.
  final DateTime? paidUntil;

  /// Shown to every player: approved, and paid until a date still to come
  /// (an ad approved by hand before paid ads existed has no end date).
  bool get live => status == 'approved' && (paidUntil == null || paidUntil!.isAfter(DateTime.now()));

  final String id, uid, title, line, contact;

  /// Background and text colours (ARGB).
  final int bg, fg;

  /// JPEG of the picture (512 x 256), or null.
  final Uint8List? image;

  /// pending (waiting for a moderator), approved (shown to every player) or
  /// rejected.
  final String status;
  final DateTime? createdAt;

  static const maxTitle = 28, maxLine = 60, maxContact = 40;

  factory UserAd.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    final b64 = j['image'] as String?;
    Uint8List? bytes;
    if (b64 != null && b64.isNotEmpty) {
      try {
        bytes = base64Decode(b64);
      } catch (_) {}
    }
    return UserAd(
      id: d.id,
      uid: j['uid'] as String? ?? '',
      title: j['title'] as String? ?? '',
      line: j['line'] as String? ?? '',
      contact: j['contact'] as String? ?? '',
      bg: (j['bg'] as num?)?.toInt() ?? 0xFF1155B5,
      fg: (j['fg'] as num?)?.toInt() ?? 0xFFFFFFFF,
      image: bytes,
      status: j['status'] as String? ?? 'pending',
      createdAt: (j['createdAt'] as Timestamp?)?.toDate(),
      paidUntil: (j['paidUntil'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'author': AppState.instance.profile.name,
    'title': title,
    'line': line,
    'contact': contact,
    'bg': bg,
    'fg': fg,
    if (image != null) 'image': base64Encode(image!),
    'status': 'pending',
    'createdAt': FieldValue.serverTimestamp(),
  };
}

/// Player ads on the billboards.
///
/// ads/{id}        uid, author, title, line, contact, bg, fg, image (base64
///                 JPEG), status, createdAt. A new ad is "pending": only its
///                 author sees it in the city until a moderator approves it.
/// admins/{uid}    moderators (created by hand in the Firebase console).
class AdService {
  AdService._();
  static final AdService instance = AdService._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  AuthService get _auth => AuthService.instance;
  CollectionReference<Map<String, dynamic>> get _ads => _db.collection('ads');

  bool get available => _auth.available;
  bool get canPost => _auth.available && _auth.signedIn;

  /// Each player may have this many ads at once.
  static const perUser = 3;

  List<UserAd>? _cache;
  DateTime? _cacheAt;

  /// Ads for the billboards: every approved ad plus the player's own ones
  /// (so they see theirs right away). Never waits more than a few seconds:
  /// offline, the city keeps its usual boards.
  Future<List<UserAd>> forCity() async {
    if (!available) return const [];
    final at = _cacheAt;
    if (_cache != null && at != null && DateTime.now().difference(at).inMinutes < 10) return _cache!;
    try {
      final approved = await _ads.where('status', isEqualTo: 'approved').limit(80).get().timeout(const Duration(seconds: 4));
      final out = [for (final d in approved.docs) UserAd.fromDoc(d)]..retainWhere((a) => a.live);
      if (canPost) {
        for (final a in await mine().timeout(const Duration(seconds: 3))) {
          if (a.status == 'pending' && !out.any((o) => o.id == a.id)) out.add(a);
        }
      }
      out.shuffle();
      _cache = out;
      _cacheAt = DateTime.now();
      return out;
    } catch (e) {
      debugPrint('Ads not loaded: $e');
      // Offline: don't wait again on every drive, try again in 2 minutes.
      _cache ??= const [];
      _cacheAt = DateTime.now().subtract(const Duration(minutes: 8));
      return _cache!;
    }
  }

  Future<List<UserAd>> mine() async {
    final q = await _ads.where('uid', isEqualTo: _auth.user!.uid).get();
    final out = [for (final d in q.docs) UserAd.fromDoc(d)];
    out.sort((a, b) => (b.createdAt ?? DateTime(2100)).compareTo(a.createdAt ?? DateTime(2100)));
    return out;
  }

  /// Saves [ad] (not yet on the road: it goes there once paid). Returns its id.
  Future<String> submit(UserAd ad) async {
    final ref = await _ads.add(ad.toJson());
    _cache = null;
    return ref.id;
  }

  /// Forget the cached list (after a payment, so the board shows at once).
  void refresh() => _cache = null;

  Future<void> delete(String id) async {
    await _ads.doc(id).delete();
    _cache = null;
  }

  // ------------------------------------------------------------ moderation

  Future<bool> isAdmin() async {
    if (!canPost) return false;
    try {
      return (await _db.collection('admins').doc(_auth.user!.uid).get()).exists;
    } catch (_) {
      return false;
    }
  }

  Future<List<UserAd>> pending() async {
    final q = await _ads.where('status', isEqualTo: 'pending').limit(50).get();
    return [for (final d in q.docs) UserAd.fromDoc(d)];
  }

  Future<void> review(String id, bool ok) async {
    await _ads.doc(id).update({'status': ok ? 'approved' : 'rejected', 'reviewedAt': FieldValue.serverTimestamp()});
    _cache = null;
  }

  // ------------------------------------------------------------ picture

  /// Crops a picked photo to the board's 2:1 shape, scales it to 512 x 256
  /// and compresses it (about 30 to 60 KB), small enough to live in the ad.
  static Future<Uint8List?> preparePicture(Uint8List bytes) => compute(_prepare, bytes);
}

Uint8List? _prepare(Uint8List bytes) {
  final src = img.decodeImage(bytes);
  if (src == null) return null;
  final oriented = img.bakeOrientation(src);
  const w = 512, h = 256;
  final cw = oriented.width, ch = oriented.height;
  // Largest 2:1 rectangle in the middle of the photo.
  final cropW = cw / ch > 2 ? ch * 2 : cw;
  final cropH = cw / ch > 2 ? ch : cw ~/ 2;
  final crop = img.copyCrop(oriented, x: (cw - cropW) ~/ 2, y: (ch - cropH) ~/ 2, width: cropW, height: cropH);
  final small = img.copyResize(crop, width: w, height: h, interpolation: img.Interpolation.average);
  return Uint8List.fromList(img.encodeJpg(small, quality: 72));
}
