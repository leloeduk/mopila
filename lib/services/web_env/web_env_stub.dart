bool get isGpuLost => false;
void reloadPage() {}
bool get isMobileWeb => false;
bool get isAndroidWeb => false;
bool get isInAppBrowser => false;
void openInChrome() {}

/// True when the app runs as an installed PWA (home-screen app).
bool get isStandalonePwa => false;

/// True on iPhone / iPad (any browser engine there is WebKit).
bool get isIosWeb => false;

/// Saves [bytes] as a download named [name]. False where unsupported.
Future<bool> downloadFile(List<int> bytes, String name, String mime) async => false;
