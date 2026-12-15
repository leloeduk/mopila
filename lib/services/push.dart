import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'auth.dart';

/// A push received while the app is open (title and text), or tapped in the
/// phone's notification shade.
class PushMessage {
  const PushMessage(this.title, this.body, {this.update = false});
  final String title, body;

  /// "A new version is out": the app offers the Play Store.
  final bool update;
}

/// Push notifications (Firebase Cloud Messaging) on the installed apps.
///
/// Every phone joins the topic "all". The server (functions/index.js) sends:
/// * a "new version" push when app_config/version { latest } changes;
/// * any message an admin writes in pushes/ { title, body }.
/// When the app is closed or in the background the phone shows them
/// itself; when it is open they come through [messages].
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  final _messages = StreamController<PushMessage>.broadcast();
  Stream<PushMessage> get messages => _messages.stream;

  bool _started = false;

  /// Asks for the permission (Android 13+, iOS) and subscribes, in the
  /// background: never delays the start of the app.
  Future<void> init() async {
    if (_started || kIsWeb || !AuthService.instance.available) return;
    _started = true;
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      await fm.subscribeToTopic('all');
      FirebaseMessaging.onMessage.listen(_forward);
      FirebaseMessaging.onMessageOpenedApp.listen(_forward);
      final first = await fm.getInitialMessage();
      if (first != null) _forward(first);
    } catch (e) {
      debugPrint('Push unavailable: $e');
    }
  }

  void _forward(RemoteMessage m) {
    final n = m.notification;
    _messages.add(PushMessage(n?.title ?? 'Mopila', n?.body ?? '', update: m.data['kind'] == 'update'));
  }
}
