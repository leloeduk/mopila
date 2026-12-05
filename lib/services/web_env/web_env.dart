// Browser environment helpers, with a no-op stub off the web.
export 'web_env_stub.dart' if (dart.library.js_interop) 'web_env_web.dart';
