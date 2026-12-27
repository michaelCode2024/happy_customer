String? loadTabConsoleSurface() => null;
void saveTabConsoleSurface(String value) {}
String? consumeSsoTokenFromUrl(String expectedSurface) => null;
void consumeSsoFlagsFromUrl() {}
bool shouldAttemptAutoSso() => false;
bool shouldAttemptSilentRedirect() => false;
void startSilentSsoRedirect(String surface) {}
void redirectSsoLogout(String surface) {}
void clearSsoSessionFlags() {}
/// 非 Web 平台默认进入登录表单。
bool isInitialSignupModeRequested() => false;
String currentBrowserOrigin() => '';
