import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/brand.dart';
import 'package:tongyu_agent_console/src/ui/platform_support.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';
import 'package:tongyu_agent_console/src/util/website.dart';

/// 登录门面适用场景枚举，区分坐席工作台与平台运营控制台。
enum LoginHeroKind {
  /// 企业与客服坐席工作台登录场景。
  agent,

  /// 平台运营与多租户管理控制台登录场景。
  platform,
}

/// KeenChat 全屏左右分栏浅色磨砂登录壳层组件。
///
/// 宽屏桌面端（视口宽度 >= 880px）采用 100% 满屏贴边左右分栏布局：
/// 1. 左栏（46% 宽度）展示 KeenChat 正圆双环水晶耳麦飞翼品牌主标、3D 晶透棱镜盾牌主视觉、
///    产品系统定位标题与三枚磨砂安全特性胶囊；
/// 2. 右栏（54% 宽度）为高留白纯白表单区，右上角提供 6 语种国旗切换器，中部固定布局展示欢迎标题、
///    零闪烁分段胶囊、置顶标签输入框与底部 44×44 圆形 Google 快捷登录入口。
/// 窄屏移动端（视口宽度 < 880px）自动收起左栏，采用顶部锚定的单栏纯白圆角卡片并展示正圆品牌主标，
/// 确保切换登录与注册标签时卡片位置及高度保持稳定不跳动。
class LoginShell extends StatelessWidget {
  /// 构建统一登录页壳层。
  ///
  /// [title] 与 [subtitle] 为右栏表单区顶部的固定主副标题；
  /// [brandTitle] 与 [brandSubtitle] 可选覆盖左栏左下角的系统名称与定位描述；
  /// [child] 为具体登录、注册或初始密码修改表单主体；
  /// [heroKind] 区分坐席台与平台超管台的默认品牌文案及 Google SSO 目标参数；
  /// [onSurfaceSwitch] 在平台控制台场景下提供返回坐席登录的切换回调；
  /// [supportOrigin] 返回当前生效的服务端地址供在线支持弹窗连接；
  /// [showGoogleSignInFooter] 控制是否在表单下方展示 Google 圆形快捷登录区。
  const LoginShell({
    super.key,
    this.icon = Icons.support_agent_rounded,
    required this.title,
    required this.subtitle,
    required this.child,
    this.brandTitle,
    this.brandSubtitle,
    this.badgeLabel,
    this.heroKind = LoginHeroKind.agent,
    this.onSurfaceSwitch,
    this.supportOrigin,
    this.showGoogleSignInFooter = true,
  });

  /// 兼容调用方传入的场景图标标识。
  final IconData icon;

  /// 右栏表单区顶部主标题（如「欢迎回来」）。
  final String title;

  /// 右栏表单区顶部引导副标题。
  final String subtitle;

  /// 左栏品牌区主标题，未传入时按 [heroKind] 自动匹配系统标准名称。
  final String? brandTitle;

  /// 左栏品牌区定位副标题，未传入时按 [heroKind] 自动匹配系统标准说明。
  final String? brandSubtitle;

  /// 嵌入右栏的登录或注册表单组件树。
  final Widget child;

  /// 兼容可选角色短标签。
  final String? badgeLabel;

  /// 当前登录入口所属业务端类型。
  final LoginHeroKind heroKind;

  /// 切换至另一登录入口的触发回调，为空时不渲染切换按钮。
  final VoidCallback? onSurfaceSwitch;

  /// 获取当前连接的服务端源地址回调，供登录帮助弹窗发起在线支持。
  final String Function()? supportOrigin;

  /// 是否在表单下方渲染「其他登录方式」及 Google 圆形快捷登录按钮。
  final bool showGoogleSignInFooter;

  static const Color _mobileCanvasBg = Color(0xFFF6F6FF);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final platform = heroKind == LoginHeroKind.platform;

    return BrowserBarChrome.top(
      color: _mobileCanvasBg,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final splitDesktop =
                constraints.maxWidth >= 880 && constraints.maxHeight >= 580;
            if (splitDesktop) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 46,
                    child: _SplitBrandShowcasePane(
                      platform: platform,
                      brandTitle: brandTitle,
                      brandSubtitle: brandSubtitle,
                    ),
                  ),
                  Expanded(
                    flex: 54,
                    child: Container(
                      color: Colors.white,
                      child: SafeArea(
                        left: false,
                        child: Column(
                          children: [
                            _LoginTopToolbar(
                              platform: platform,
                              onSurfaceSwitch: onSurfaceSwitch,
                            ),
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, rightBox) {
                                  return SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                      36,
                                      8,
                                      36,
                                      24,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: (rightBox.maxHeight - 32)
                                            .clamp(0.0, double.infinity),
                                      ),
                                      child: Center(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 384,
                                          ),
                                          child: _LoginFormContent(
                                            theme: theme,
                                            platform: platform,
                                            showTopLogo: false,
                                            title: title,
                                            subtitle: subtitle,
                                            supportOrigin: supportOrigin,
                                            showGoogleSignInFooter:
                                                showGoogleSignInFooter,
                                            child: child,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }

            // 窄屏手机端（< 880px）：隐藏左栏，采用顶部锚定卡片布局，防止切换标签或弹起键盘时卡片上下跳动。
            return Container(
              color: _mobileCanvasBg,
              child: SafeArea(
                child: Column(
                  children: [
                    _LoginTopToolbar(
                      platform: platform,
                      onSurfaceSwitch: onSurfaceSwitch,
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(
                                22,
                                24,
                                22,
                                20,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFFE6E4F6),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x12131B2E),
                                    blurRadius: 32,
                                    offset: Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: _LoginFormContent(
                                theme: theme,
                                platform: platform,
                                showTopLogo: true,
                                title: title,
                                subtitle: subtitle,
                                supportOrigin: supportOrigin,
                                showGoogleSignInFooter:
                                    showGoogleSignInFooter,
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 右栏顶部工具条，提供平台/坐席入口切换与 6 语种国旗切换下拉框。
class _LoginTopToolbar extends StatelessWidget {
  const _LoginTopToolbar({
    required this.platform,
    required this.onSurfaceSwitch,
  });

  final bool platform;
  final VoidCallback? onSurfaceSwitch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (platform && onSurfaceSwitch != null) ...[
            TextButton(
              onPressed: onSurfaceSwitch,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF55607A),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(
                AppLocale.tr('切换坐席登录', 'Agent Sign In'),
                style: const TextStyle(
                  fontFamily: 'SportsChinese',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          const LanguageSwitchButton(),
        ],
      ),
    );
  }
}

/// 右栏居中登录表单核心区（欢迎标题 + 表单字段 + 底部 Google 圆形快捷登录 + 安全辅助栏）。
class _LoginFormContent extends StatelessWidget {
  const _LoginFormContent({
    required this.theme,
    required this.platform,
    required this.showTopLogo,
    required this.title,
    required this.subtitle,
    required this.child,
    this.supportOrigin,
    this.showGoogleSignInFooter = true,
  });

  final ThemeData theme;
  final bool platform;
  final bool showTopLogo;
  final String title;
  final String subtitle;
  final Widget child;
  final String Function()? supportOrigin;
  final bool showGoogleSignInFooter;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTopLogo) ...[
          const Center(child: _KeenChatCircleBadge(size: 48)),
          const SizedBox(height: 12),
        ],
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'SportsChinese',
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: Color(0xFF131B2E),
            letterSpacing: -0.4,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'SportsChinese',
            fontSize: 13.5,
            height: 1.45,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 22),
        Theme(
          data: theme.copyWith(
            splashFactory: NoSplash.splashFactory,
            highlightColor: const Color(0x00FFFFFF),
            splashColor: const Color(0x00FFFFFF),
            hoverColor: const Color(0x08635BFF),
            inputDecorationTheme: theme.inputDecorationTheme.copyWith(
              filled: true,
              fillColor: const Color(0xFFF6F6FF),
              isDense: true,
              hintStyle: const TextStyle(
                fontFamily: 'SportsChinese',
                fontSize: 13.5,
                color: Color(0xFF68758C),
                fontWeight: FontWeight.w400,
              ),
              prefixIconColor: const Color(0xFF68758C),
              suffixIconColor: const Color(0xFF64748B),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE6E4F6)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE6E4F6)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(
                  color: Color(0xFF701CEB),
                  width: 1.5,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE11D48)),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(
                  color: Color(0xFFE11D48),
                  width: 1.5,
                ),
              ),
            ),
          ),
          child: AutofillGroup(child: child),
        ),
        if (canOpenWebsite && showGoogleSignInFooter) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Divider(color: Color(0xFFE6E4F6), height: 1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  AppLocale.tr('其他登录方式', 'Other sign-in methods'),
                  style: const TextStyle(
                    fontFamily: 'SportsChinese',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF68758C),
                  ),
                ),
              ),
              const Expanded(
                child: Divider(color: Color(0xFFE6E4F6), height: 1),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Center(
            child: Tooltip(
              message: AppLocale.tr(
                '使用 Google 账号登录',
                'Sign in with Google',
              ),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => openGoogleSso(platform ? 'platform' : 'agent'),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFE6E4F6)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x12131B2E),
                          blurRadius: 10,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Center(child: GoogleLogoMark(size: 20)),
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (platform)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 14,
                color: Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  AppLocale.tr(
                    '受统一身份认证保护 · 仅限授权管理员访问',
                    'Protected by unified SSO · Authorized admins only',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'SportsChinese',
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          )
        else
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 6,
            children: [
              TextButton.icon(
                onPressed: () => _showLoginHelp(
                  context,
                  platform,
                  supportOrigin?.call(),
                ),
                icon: const Icon(Icons.shield_outlined, size: 14),
                label: Text(
                  AppLocale.tr('登录帮助与支持', 'Sign-in Help'),
                  style: const TextStyle(
                    fontFamily: 'SportsChinese',
                    fontSize: 12,
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF64748B),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              if (canOpenWebsite && canReturnToWebsite)
                TextButton.icon(
                  onPressed: openDownloads,
                  icon: const Icon(Icons.download_rounded, size: 14),
                  label: Text(
                    AppLocale.tr('全端客户端下载', 'Download Apps'),
                    style: const TextStyle(
                      fontFamily: 'SportsChinese',
                      fontSize: 12,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF64748B),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// KeenChat 正圆无白框高清品牌徽标容器，仅附带柔和弥散投影以保持双环水晶质感。
class _KeenChatCircleBadge extends StatelessWidget {
  const _KeenChatCircleBadge({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x22635BFF),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: TongYuLogoMark(size: size),
    );
  }
}

void _showLoginHelp(BuildContext context, bool platform, String? origin) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(AppLocale.tr('登录说明', 'Sign-In Help')),
      content: Text(
        platform
            ? AppLocale.tr(
                '请使用已授权账号登录控制台。',
                'Sign in with an authorized account.',
              )
            : AppLocale.tr(
                '支持使用已绑定的 Google 账号一键登录，或输入企业管理员分配的企业标识、账号与密码登录。',
                'Sign in with your linked Google account in one click, or enter your workspace slug, username, and password.',
              ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(dialogContext);
            openPlatformSupport(
              context,
              origin: origin,
              subject: 'KeenChat 登录咨询',
            );
          },
          child: Text(AppLocale.tr('联系在线支持', 'Contact Support')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(AppLocale.tr('知道了', 'Got it')),
        ),
      ],
    ),
  );
}

/// 置顶独立标题表单项包装器，对齐全自营登录页标准（字段名独立置于输入框上方 6px）。
class LoginLabeledField extends StatelessWidget {
  /// 构建带上方独立标签的登录表单字段。
  ///
  /// [label] 为输入框正上方的字段标题，[child] 为对应的输入框控件。
  const LoginLabeledField({
    super.key,
    required this.label,
    required this.child,
  });

  /// 字段上方独立标题文本。
  final String label;

  /// 下方输入框组件。
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'SportsChinese',
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
            height: 1.3,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// 零闪色滑动式双项分段胶囊切换条（如「账号登录 / 免费注册体验」或「账号登录 / 申请注册」）。
///
/// 采用恒定纯白指示滑块通过 [AnimatedAlign] 在轨道内平滑位移，不进行透明背景色插值或阴影开关切换，
/// 并使用无水波纹点击手势彻底消除切换瞬间的灰影闪烁。
class LoginModeSegmentedBar extends StatelessWidget {
  /// 构建登录模式分段胶囊切换栏。
  ///
  /// [firstLabel] 与 [secondLabel] 为左右两项文案，[secondSelected] 为 true 时滑块滑向右项，
  /// [onSelectSecond] 在用户点击非当前激活项时回调目标布尔状态。
  const LoginModeSegmentedBar({
    super.key,
    required this.firstLabel,
    required this.secondLabel,
    required this.secondSelected,
    required this.busy,
    required this.onSelectSecond,
  });

  /// 左侧首项标签文案。
  final String firstLabel;

  /// 右侧次项标签文案。
  final String secondLabel;

  /// 当前是否选中右侧次项。
  final bool secondSelected;

  /// 是否处于提交加载锁定态。
  final bool busy;

  /// 切换选中项回调（false 表示左项，true 表示右项）。
  final ValueChanged<bool> onSelectSecond;

  @override
  Widget build(BuildContext context) {
    if (MobileWorkspaceTabs.forPhone(context)) {
      return IgnorePointer(
        ignoring: busy,
        child: MobileWorkspaceTabs(
          specs: [
            LuminousSegmentedTabSpec(
              label: firstLabel,
              icon: Icons.person_rounded,
              palette: KeenChatIconPalettes.inbox,
            ),
            LuminousSegmentedTabSpec(
              label: secondLabel,
              icon: Icons.person_add_alt_1_rounded,
              palette: KeenChatIconPalettes.groups,
            ),
          ],
          selectedIndex: secondSelected ? 1 : 0,
          onSelected: (index) {
            if (!busy && secondSelected != (index == 1)) onSelectSecond(index == 1);
          },
        ),
      );
    }
    return Container(
      height: 42,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F3FA),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE6E9F8)),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment:
                secondSelected ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x06131B2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final item in [
                (false, firstLabel),
                (true, secondLabel),
              ])
                Expanded(
                  child: MouseRegion(
                    cursor: (busy || secondSelected == item.$1)
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: (busy || secondSelected == item.$1)
                          ? null
                          : () => onSelectSecond(item.$1),
                      child: Center(
                        child: Text(
                          item.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'SportsChinese',
                            fontSize: 13,
                            fontWeight: secondSelected == item.$1
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: secondSelected == item.$1
                                ? const Color(0xFF701CEB)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 固定高度双态堆叠容器，以两个分支中较高的内在高度锁定布局槽位，防止切换标签时手机端卡片高度跳动。
class LoginStableHeightStack extends StatelessWidget {
  /// 构建等高稳定切换容器。
  ///
  /// [showSecond] 控制当前可见且可交互的分支，未激活分支仅做透明高度撑开，不响应指针或焦点。
  const LoginStableHeightStack({
    super.key,
    required this.showSecond,
    required this.firstChild,
    required this.secondChild,
  });

  /// 是否展示第二个分支。
  final bool showSecond;

  /// 第一个分支组件树（如账号登录表单）。
  final Widget firstChild;

  /// 第二个分支组件树（如注册或申请表单）。
  final Widget secondChild;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        ExcludeSemantics(
          excluding: showSecond,
          child: ExcludeFocus(
            excluding: showSecond,
            child: IgnorePointer(
              ignoring: showSecond,
              child: Opacity(
                opacity: showSecond ? 0.0 : 1.0,
                child: firstChild,
              ),
            ),
          ),
        ),
        ExcludeSemantics(
          excluding: !showSecond,
          child: ExcludeFocus(
            excluding: !showSecond,
            child: IgnorePointer(
              ignoring: !showSecond,
              child: Opacity(
                opacity: showSecond ? 1.0 : 0.0,
                child: secondChild,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 独立客户端场景下的可折叠服务器地址配置区。
class LoginAdvancedServerField extends StatelessWidget {
  /// 构建可折叠服务器连接地址配置组件。
  ///
  /// [controller] 绑定服务器 URL 文本，[expanded] 控制折叠面板开合，
  /// [onExpansionChanged] 在用户点击展开或收起时触发状态同步。
  const LoginAdvancedServerField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.expanded,
    required this.onExpansionChanged,
  });

  /// 服务器地址输入控制器。
  final TextEditingController controller;

  /// 输入与折叠交互是否可用。
  final bool enabled;

  /// 当前是否展开显示输入框。
  final bool expanded;

  /// 展开状态变更回调。
  final ValueChanged<bool> onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: MouseRegion(
            cursor:
                enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? () => onExpansionChanged(!expanded) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.dns_outlined,
                      size: 13.5,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      AppLocale.tr('服务器连接设置', 'Server Connection'),
                      style: const TextStyle(
                        fontFamily: 'SportsChinese',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: const Color(0xFF64748B),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 6),
          LoginLabeledField(
            label: AppLocale.tr('服务器地址', 'Server URL'),
            child: TextFormField(
              controller: controller,
              enabled: enabled,
              keyboardType: TextInputType.url,
              autocorrect: false,
              style: const TextStyle(
                fontFamily: 'SportsChinese',
                fontSize: 13.5,
                color: Color(0xFF131B2E),
              ),
              decoration: const InputDecoration(
                hintText: 'https://chat.kitspry.com',
                prefixIcon: Icon(Icons.link_rounded, size: 18),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? AppLocale.tr('请填写服务器地址', 'Please enter server URL')
                  : null,
            ),
          ),
        ],
      ],
    );
  }
}

/// 表单字段分组透传容器。
class LoginFieldSection extends StatelessWidget {
  /// 构建登录字段分组容器。
  const LoginFieldSection({
    super.key,
    required this.label,
    required this.child,
  });

  /// 语义分组名称。
  final String label;

  /// 子字段组件树。
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// 账号密码主提交按钮，采用全生态统一紫靛流光渐变与高对比白字。
class LoginSubmitButton extends StatelessWidget {
  /// 构建登录与注册主提交按钮。
  ///
  /// [label] 为正常态按钮文案，[busyLabel] 可选自定义加载态提示语，
  /// [busy] 为 true 时展示白色旋转指示器并阻止重复点击。
  const LoginSubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
    this.busyLabel,
  });

  /// 按钮主文案。
  final String label;

  /// 加载中状态提示文案，为空时默认展示「正在验证…」。
  final String? busyLabel;

  /// 是否处于异步请求执行态。
  final bool busy;

  /// 点击提交回调。
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => LuminousPrimaryButton(
      label: label,
      busy: busy,
      busyLabel: busyLabel ?? AppLocale.tr('正在验证…', 'Signing in…'),
      onPressed: onPressed,
      block: true,
      height: 44);
}

/// 方案 A 宽屏登录页左栏（46%）浅色磨砂品牌展示面。
///
/// 顶部展示 KeenChat 正圆双环水晶耳麦飞翼品牌主标与品牌名称，
/// 中部绘制 3D 晶透双层水晶盾牌与三角棱镜主视觉，底部展示系统定位标题与三枚磨砂安全特性胶囊。
class _SplitBrandShowcasePane extends StatelessWidget {
  const _SplitBrandShowcasePane({
    required this.platform,
    this.brandTitle,
    this.brandSubtitle,
  });

  final bool platform;
  final String? brandTitle;
  final String? brandSubtitle;

  Widget _buildFeaturePill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 15, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFE6E4F6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12131B2E),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6.5),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF8B83FF),
                  Color(0xFF701CEB),
                  Color(0xFF4B3FE0),
                ],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x28635BFF),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Icon(icon, size: 12.5, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'SportsChinese',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedTitle = (brandTitle != null && brandTitle!.trim().isNotEmpty)
        ? brandTitle!
        : (platform
            ? AppLocale.tr('KeenChat 平台超管台', 'KeenChat Admin Console')
            : AppLocale.tr('KeenChat 客服工作台', 'KeenChat Agent Workspace'));
    final resolvedSub =
        (brandSubtitle != null && brandSubtitle!.trim().isNotEmpty)
            ? brandSubtitle!
            : (platform
                ? AppLocale.tr(
                    '统一身份认证与多租户算力配额安全管理入口',
                    'Unified authentication & multi-tenant quota management',
                  )
                : AppLocale.tr(
                    'AI 智能接待与全球多语客服实时协作中枢',
                    'AI reception & real-time multilingual customer support hub',
                  ));

    final pills = platform
        ? <(IconData, String)>[
            (
              Icons.search_rounded,
              AppLocale.tr('全链路审计追踪', 'Full Audit Trail'),
            ),
            (
              Icons.lock_outline_rounded,
              AppLocale.tr('企业级会话加密', 'Enterprise Session Encryption'),
            ),
            (
              Icons.devices_rounded,
              AppLocale.tr('多端协同审批', 'Multi-Device Approval'),
            ),
          ]
        : <(IconData, String)>[
            (
              Icons.forum_outlined,
              AppLocale.tr('多渠道与电报实时同步', 'Omnichannel & Telegram Sync'),
            ),
            (
              Icons.lock_outline_rounded,
              AppLocale.tr('企业级会话加密', 'Enterprise Session Encryption'),
            ),
            (
              Icons.verified_user_outlined,
              AppLocale.tr('全链路审计追踪', 'Full Audit Trail'),
            ),
          ];

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xfff6f6ff),
        image: DecorationImage(
            image: AssetImage('assets/icons/kc-wave.webp'), fit: BoxFit.cover),
        border: Border(right: BorderSide(color: Color(0xFFE6E4F6))),
      ),
      child: Stack(
        children: [
          SafeArea(
            right: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(48, 38, 44, 44),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const _KeenChatCircleBadge(size: 38),
                      const SizedBox(width: 12),
                      Text(
                        AppLocale.tr('KeenChat AI 客服', 'KeenChat Console'),
                        style: const TextStyle(
                          fontFamily: 'SportsChinese',
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF131B2E),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                      child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                        child: platform
                            ? const SizedBox(
                                width: 268,
                                height: 236,
                                child: CustomPaint(
                                    painter: _CrystalShieldPrismPainter()))
                            : const _LoginConversation()),
                  )),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        resolvedTitle,
                        style: const TextStyle(
                          fontFamily: 'SportsChinese',
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF131B2E),
                          letterSpacing: -0.4,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        resolvedSub,
                        style: const TextStyle(
                          fontFamily: 'SportsChinese',
                          fontSize: 14.5,
                          height: 1.55,
                          color: Color(0xFF55607A),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Wrap(
                        runSpacing: 8,
                        spacing: 10,
                        children: [
                          for (final pill in pills)
                            _buildFeaturePill(pill.$1, pill.$2),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 登录前仅展示本地示例，避免读取任何访客记录。
class _LoginConversation extends StatelessWidget {
  const _LoginConversation();

  @override
  Widget build(BuildContext context) {
    Widget bubble(String text, {bool mine = false}) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
              color: mine ? const Color(0xffeee8ff) : const Color(0xfff6f7fc),
              borderRadius: BorderRadius.circular(16)),
          child: Text(text, style: const TextStyle(fontSize: 15, height: 1.5)),
        ));
    return FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          width: 430,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xffe6e4f6))),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Image.asset('assets/icons/nav_chat.png', width: 26),
                  const SizedBox(width: 9),
                  Text(AppLocale.tr('客户会话', 'Conversations'),
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600))
                ]),
                const Divider(height: 32),
                const Text('Emma  ·  10:24'),
                const SizedBox(height: 8),
                bubble(AppLocale.tr('Do you ship to Japan?\n可以发货到日本吗？',
                    '日本への配送は可能ですか？\nDo you ship to Japan?')),
                const SizedBox(height: 16),
                bubble(
                    AppLocale.tr('可以的，请提供收货城市，我帮您确认运费。',
                        'Yes. Which city are you in? I can check the shipping cost.'),
                    mine: true),
              ]),
        ));
  }
}

/// 3D 晶透双层光学水晶盾牌与前置三角棱镜折射矢量绘制器，对齐全自营登录母版主视觉。
class _CrystalShieldPrismPainter extends CustomPainter {
  const _CrystalShieldPrismPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final sx = size.width / 220.0;
    final sy = size.height / 200.0;
    final scale = sx < sy ? sx : sy;
    final dx = (size.width - 220.0 * scale) / 2.0;
    final dy = (size.height - 200.0 * scale) / 2.0;
    canvas.translate(dx, dy);
    canvas.scale(scale);

    // 底部漫反射紫靛椭圆地影
    const floorRect = Rect.fromLTWH(48, 165, 136, 24);
    final floorPaint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0x327C3AED), Color(0x007C3AED)],
      ).createShader(floorRect);
    canvas.drawOval(floorRect, floorPaint);

    // 外层 3D 晶透水晶盾牌路径
    final outerShield = Path()
      ..moveTo(128, 22)
      ..lineTo(182, 43)
      ..lineTo(182, 98)
      ..cubicTo(182, 135, 159, 162, 128, 176)
      ..cubicTo(97, 162, 74, 135, 74, 98)
      ..lineTo(74, 43)
      ..close();

    canvas.drawShadow(outerShield, const Color(0x36635BFF), 14, false);

    const shieldBounds = Rect.fromLTWH(74, 22, 108, 154);
    final outerFill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xF2FFFFFF),
          Color(0xC8DDD6FE),
          Color(0x96A78BFA),
          Color(0x787C3AED),
        ],
        stops: [0.0, 0.45, 0.78, 1.0],
      ).createShader(shieldBounds);
    canvas.drawPath(outerShield, outerFill);

    // 盾牌右侧折射分面微光
    final rightFacet = Path()
      ..moveTo(128, 22)
      ..lineTo(182, 43)
      ..lineTo(182, 98)
      ..cubicTo(182, 135, 159, 162, 128, 176)
      ..close();
    canvas.drawPath(
      rightFacet,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomRight,
          colors: [Color(0x28FFFFFF), Color(0x2E635BFF)],
        ).createShader(shieldBounds),
    );

    final outerStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFAFFFFFF), Color(0x887C3AED)],
      ).createShader(shieldBounds);
    canvas.drawPath(outerShield, outerStroke);

    // 内层嵌套高光晶面盾牌
    final innerShield = Path()
      ..moveTo(128, 35)
      ..lineTo(169, 51)
      ..lineTo(169, 97)
      ..cubicTo(169, 127, 151, 149, 128, 161)
      ..cubicTo(105, 149, 87, 127, 87, 97)
      ..lineTo(87, 51)
      ..close();
    canvas.drawPath(
      innerShield,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x66FFFFFF), Color(0x18FFFFFF)],
        ).createShader(shieldBounds),
    );
    canvas.drawPath(
      innerShield,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = const Color(0xB3FFFFFF),
    );

    // 前置 3D 光学三角棱镜（左亮面 + 右紫青折射面 + 晶棱描边）
    final prismMain = Path()
      ..moveTo(72, 70)
      ..lineTo(112, 136)
      ..lineTo(34, 126)
      ..close();
    canvas.drawShadow(prismMain, const Color(0x33635BFF), 10, false);

    const prismBounds = Rect.fromLTWH(34, 70, 78, 76);
    canvas.drawPath(
      prismMain,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xF8FFFFFF),
            Color(0xD4C4B5FD),
            Color(0x996366F1),
          ],
        ).createShader(prismBounds),
    );

    final prismLeftFacet = Path()
      ..moveTo(72, 70)
      ..lineTo(79, 144)
      ..lineTo(34, 126)
      ..close();
    canvas.drawPath(
      prismLeftFacet,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomLeft,
          colors: [Color(0xB8FFFFFF), Color(0x40DDD6FE)],
        ).createShader(prismBounds),
    );

    final prismRightFacet = Path()
      ..moveTo(72, 70)
      ..lineTo(112, 136)
      ..lineTo(79, 144)
      ..close();
    canvas.drawPath(
      prismRightFacet,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomRight,
          colors: [Color(0x44A5B4FC), Color(0x66635BFF)],
        ).createShader(prismBounds),
    );

    final prismOutline = Path()
      ..moveTo(72, 70)
      ..lineTo(112, 136)
      ..lineTo(79, 144)
      ..lineTo(34, 126)
      ..close();
    canvas.drawPath(
      prismOutline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.8
        ..color = const Color(0xEBFFFFFF),
    );
    canvas.drawLine(
      const Offset(72, 70),
      const Offset(79, 144),
      Paint()
        ..strokeWidth = 1.2
        ..color = const Color(0xCCFFFFFF),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
