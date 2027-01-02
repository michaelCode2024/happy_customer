/// Web 环境：非原生 Android 安装包。
bool get runningOnAndroid => false;

/// Web 环境：非独立桌面安装包。
bool get runningOnDesktopClient => false;

/// Web 环境：无原生桌面发行清单键名。
String get desktopPlatformKey => '';
