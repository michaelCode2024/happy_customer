// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'package:web/web.dart' as web;

bool get canOpenWebsite => true;

/// iOS 主屏幕书签把 `navigator.standalone` 设为 true，标准 display-mode 查不到。
extension type _IosNavigator(web.Navigator _) implements web.Navigator {
  external bool? get standalone;
}

/// 主屏幕启动的书签包和 PWA 都属于客户端入口；兼容已安装的旧书签，
/// 通过运行模式识别，不要求用户重新下载描述文件。
bool get canReturnToWebsite =>
    !html.window.matchMedia('(display-mode: standalone)').matches &&
    !html.window.matchMedia('(display-mode: fullscreen)').matches &&
    _IosNavigator(web.window.navigator).standalone != true;

/// 官网统一指向 KitSpry 总官网。
void openWebsite() => html.window.location.assign('https://kitspry.com/zh/keenchat/');

void openDownloads() => html.window.open('/downloads/', '_blank');

/// 清除当前标签页的退出/探测标记后跳转 Google 账号选择器登录。
void openGoogleSso(String surface) {
  try {
    html.window.sessionStorage.remove('kc_logged_out');
    html.window.sessionStorage.remove('kc_sso_probed');
  } catch (_) {}
  html.window.location.assign(
      '/api/v1/auth/google?surface=${Uri.encodeQueryComponent(surface)}&prompt=select_account');
}
