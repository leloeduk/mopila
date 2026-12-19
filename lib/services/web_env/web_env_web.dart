import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

@JS('mopilaEnv.standalone')
external bool? get _standalone;

@JS('mopilaEnv.ios')
external bool? get _ios;

@JS('mopilaEnv.mobile')
external bool? get _mobile;

@JS('mopilaEnv.inApp')
external bool? get _inApp;

@JS('mopilaEnv.android')
external bool? get _android;

@JS('mopilaGpuLost')
external bool? get _gpuLost;

/// True once the browser has dropped the 3D (WebGL context lost).
bool get isGpuLost => _gpuLost ?? false;

/// Reloads the page (the only way to get the 3D back after [isGpuLost]).
void reloadPage() => web.window.location.reload();

/// True on a phone or tablet browser.
bool get isMobileWeb => _mobile ?? false;

/// True on Android's browsers.
bool get isAndroidWeb => _android ?? false;

/// True inside an app's built-in browser (Facebook, TikTok…), where Google
/// sign-in is refused.
bool get isInAppBrowser => _inApp ?? false;

/// Opens the current page in Chrome (Android), out of an in-app browser.
void openInChrome() {
  final u = Uri.base;
  final intent = 'intent://${u.host}${u.path}${u.hasQuery ? '?${u.query}' : ''}'
      '#Intent;scheme=https;package=com.android.chrome;S.browser_fallback_url=${Uri.encodeComponent(u.toString())};end';
  web.window.location.href = intent;
}

/// True when the app runs as an installed PWA (home-screen app).
bool get isStandalonePwa => _standalone ?? false;

/// True on iPhone / iPad (any browser engine there is WebKit).
bool get isIosWeb => _ios ?? false;

/// Saves [bytes] as a download named [name] (the browser's download bar).
Future<bool> downloadFile(List<int> bytes, String name, String mime) async {
  final blob = web.Blob([Uint8List.fromList(bytes).toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body?.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
  return true;
}
