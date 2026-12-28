// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

String? loadTabConsoleSurface() {
  final explicit = Uri.base.queryParameters['surface'];
  if (explicit == 'agent' || explicit == 'platform') return explicit;
  try {
    return html.window.sessionStorage['tongyu.consoleSurface'];
  } catch (_) {
    return null;
  }
}

void saveTabConsoleSurface(String value) {
  try {
    html.window.sessionStorage['tongyu.consoleSurface'] = value;
  } catch (_) {}
  // 官网显式指定企业/平台入口；页内切换时同步 URL，刷新后仍回到用户选择的门面。
  if (value == 'agent' || value == 'platform') {
    final uri = Uri.base;
    final query = Map<String, String>.from(uri.queryParameters)
      ..['surface'] = value;
    html.window.history
        .replaceState(null, '', uri.replace(queryParameters: query).toString());
  }
}

String? consumeSsoTokenFromUrl(String expectedSurface) {
  final uri = Uri.base;
  final token = uri.queryParameters['sso_token'];
  if (token == null || token.trim().isEmpty) return null;
  final surface = uri.queryParameters['surface'] ?? 'agent';
  if (surface != expectedSurface) return null;
  final query = Map<String, String>.from(uri.queryParameters)..remove('sso_token');
  final cleaned = query.isEmpty
      ? uri.replace(queryParameters: null).toString().replaceFirst(RegExp(r'\?$'), '')
      : uri.replace(queryParameters: query).toString();
  html.window.history.replaceState(null, '', cleaned);
  return token.trim();
}

/// 解析并清理 URL 中的静默探测与同步退出标记，写入 sessionStorage 防止重复跳转。
void consumeSsoFlagsFromUrl() {
  final uri = Uri.base;
  var changed = false;
  final query = Map<String, String>.from(uri.queryParameters);
  if (query.remove('sso_logged_out') == '1') {
    try {
      html.window.sessionStorage['kc_logged_out'] = '1';
      html.window.sessionStorage.remove('kc_sso_probed');
    } catch (_) {}
    changed = true;
  }
  if (query.remove('sso_silent') == '0') {
    try {
      html.window.sessionStorage['kc_sso_probed'] = '1';
    } catch (_) {}
    changed = true;
  }
  if (changed) {
    final cleaned = query.isEmpty
        ? uri.replace(queryParameters: null).toString().replaceFirst(RegExp(r'\?$'), '')
        : uri.replace(queryParameters: query).toString();
    html.window.history.replaceState(null, '', cleaned);
  }
}

/// 判断当前标签页是否允许自动尝试统一认证登录（显式退出后不再自动拉回）。
bool shouldAttemptAutoSso() {
  try {
    return html.window.sessionStorage['kc_logged_out'] != '1';
  } catch (_) {
    return true;
  }
}

/// 判断当前标签页是否允许发起一次 prompt=none 静默认证跳转。
bool shouldAttemptSilentRedirect() {
  try {
    return html.window.sessionStorage['kc_logged_out'] != '1' &&
        html.window.sessionStorage['kc_sso_probed'] != '1';
  } catch (_) {
    return false;
  }
}

/// 发起单次 prompt=none 静默探测跳转，避免未登录时循环重定向，并透传套餐与支付意图参数。
void startSilentSsoRedirect(String surface) {
  try {
    html.window.sessionStorage['kc_sso_probed'] = '1';
  } catch (_) {}
  final current = Uri.base.queryParameters;
  final params = <String, String>{
    'surface': surface,
    'prompt': 'none',
  };
  for (final key in const ['plan', 'pay', 'mode', 'lang']) {
    final val = current[key]?.trim();
    if (val != null && val.isNotEmpty) {
      params[key] = val;
    }
  }
  final target = Uri(path: '/api/v1/auth/google', queryParameters: params);
  html.window.location.replace(target.toString());
}

/// 退出登录后跳转统一登录中心注销共享根域会话。
void redirectSsoLogout(String surface) {
  try {
    html.window.sessionStorage['kc_logged_out'] = '1';
  } catch (_) {}
  html.window.location.assign(
      '/api/v1/auth/sso-logout?surface=${Uri.encodeQueryComponent(surface)}');
}

/// 清除静默探测与退出拦截标记，用于手动点击登录按钮时恢复完整流程。
void clearSsoSessionFlags() {
  try {
    html.window.sessionStorage.remove('kc_logged_out');
    html.window.sessionStorage.remove('kc_sso_probed');
  } catch (_) {}
}

/// 判断当前 URL 是否显式指定直接进入免费注册体验模式（`mode=signup`、`mode=register` 或 `signup=1`）。
bool isInitialSignupModeRequested() {
  final params = Uri.base.queryParameters;
  return params['mode'] == 'signup' ||
      params['mode'] == 'register' ||
      params['signup'] == '1';
}

String currentBrowserOrigin() => Uri.base.origin;
