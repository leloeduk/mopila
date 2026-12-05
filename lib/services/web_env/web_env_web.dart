import 'dart:js_interop';

@JS('mopilaEnv.standalone')
external bool? get _standalone;

@JS('mopilaEnv.ios')
external bool? get _ios;

/// True when the app runs as an installed PWA (home-screen app).
bool get isStandalonePwa => _standalone ?? false;

/// True on iPhone / iPad (any browser engine there is WebKit).
bool get isIosWeb => _ios ?? false;
