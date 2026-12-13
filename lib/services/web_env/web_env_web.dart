import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

@JS('mopilaEnv.standalone')
external bool? get _standalone;

@JS('mopilaEnv.ios')
external bool? get _ios;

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
