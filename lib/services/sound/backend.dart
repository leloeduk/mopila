// Audio output: Web Audio + speech synthesis in the browser, audio players
// and text-to-speech on phones.
export 'backend_native.dart' if (dart.library.js_interop) 'backend_web.dart';
