import 'dart:io';

/// 当前是否运行在原生 Android 安装包环境。
bool get runningOnAndroid => Platform.isAndroid;

/// 当前是否运行在 Windows 或 macOS 独立桌面客户端安装包环境。
bool get runningOnDesktopClient => Platform.isWindows || Platform.isMacOS;

/// 返回当前桌面端对应的发行清单平台键名（`windows` 或 `macos`），非桌面端返回空串。
String get desktopPlatformKey {
  if (Platform.isWindows) return 'windows';
  if (Platform.isMacOS) return 'macos';
  return '';
}
