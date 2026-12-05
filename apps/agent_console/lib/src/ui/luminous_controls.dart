import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';

/// Luminous 新版弹窗统一骨架。
///
/// 采用 18px 纯白圆角悬浮卡、浅紫极光渐变顶栏（配彩色微立体或 3D 磨砂图标方章）、
/// 独立滚动正文区以及底部浅紫收口操作栏，替代老式系统默认弹窗。
class LuminousDialog extends StatelessWidget {
  /// 构造一个 Luminous 风格悬浮弹窗。
  ///
  /// [title] 为弹窗主标题，[subtitle] 为可选业务说明，[content] 为正文控件，
  /// [actions] 为底部按钮列表，[width] 默认 540px，[asset3d] 优先于 [icon]。
  const LuminousDialog({
    super.key,
    required this.title,
    required this.content,
    this.subtitle,
    this.icon = Icons.auto_awesome_rounded,
    this.palette = KeenChatIconPalettes.ai,
    this.asset3d,
    this.error,
    this.actions = const [],
    this.width = 540,
    this.busy = false,
    this.contentPadding = const EdgeInsets.fromLTRB(24, 20, 24, 20),
    this.scrollable = true,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final KeenChatIconPalette palette;
  final KeenChat3dAsset? asset3d;
  final String? error;
  final Widget content;
  final List<Widget> actions;
  final double width;
  final bool busy;
  final EdgeInsetsGeometry contentPadding;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final maxH = MediaQuery.sizeOf(context).height - 40;

    return PopScope(
      canPop: !busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(20),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width, maxHeight: maxH),
          child: Container(
            decoration: BoxDecoration(
              color: dark ? scheme.surface : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: dark ? scheme.outlineVariant : const Color(0xFFE2E7FF),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24131B2E),
                  blurRadius: 36,
                  offset: Offset(0, 14),
                ),
                BoxShadow(
                  color: Color(0x14635BFF),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 浅紫极光渐变顶栏
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 18, 16, 16),
                    decoration: BoxDecoration(
                      gradient: dark
                          ? null
                          : const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFFFAF8FF), Color(0xFFF2F3FF)],
                            ),
                      color: dark ? scheme.surfaceContainerHigh : null,
                      border: Border(
                        bottom: BorderSide(
                          color: dark
                              ? scheme.outlineVariant
                              : const Color(0xFFE2E7FF),
                        ),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (asset3d != null)
                          KeenChat3dGlassIcon(asset: asset3d!, size: 36)
                        else
                          KeenChatColorBadge(
                            icon: icon,
                            palette: palette,
                            size: 36,
                            radius: 10,
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                  color: dark ? Colors.white : RelayTheme.ink,
                                ),
                              ),
                              if (subtitle != null && subtitle!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: dark
                                        ? scheme.onSurfaceVariant
                                        : RelayTheme.muted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: busy ? null : () => Navigator.pop(context),
                          style: IconButton.styleFrom(
                            backgroundColor: dark
                                ? scheme.surfaceContainerHighest
                                : Colors.white.withAlpha(200),
                            minimumSize: const Size(30, 30),
                            padding: EdgeInsets.zero,
                          ),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: dark
                                ? scheme.onSurfaceVariant
                                : RelayTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (error != null && error!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECDD3)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                size: 17, color: Color(0xFFE11D48)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                error!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFFBE123C),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Flexible(
                    child: scrollable
                        ? SingleChildScrollView(
                            padding: contentPadding,
                            child: AbsorbPointer(
                              absorbing: busy,
                              child: content,
                            ),
                          )
                        : Padding(
                            padding: contentPadding,
                            child: AbsorbPointer(
                              absorbing: busy,
                              child: content,
                            ),
                          ),
                  ),
                  if (actions.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 14),
                      decoration: BoxDecoration(
                        color: dark
                            ? scheme.surfaceContainerLow
                            : const Color(0xFFFAF8FF),
                        border: Border(
                          top: BorderSide(
                            color: dark
                                ? scheme.outlineVariant
                                : const Color(0xFFE2E7FF),
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          for (var i = 0; i < actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            actions[i],
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Luminous 紫靛渐变主操作按钮。
///
/// 统一用于弹窗确认、保存规则与关键提交操作。
class LuminousPrimaryButton extends StatelessWidget {
  /// 创建一个紫靛渐变圆角主按钮。
  const LuminousPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.busyLabel = '正在提交…',
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final String busyLabel;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final disabled = busy || onPressed == null;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: disabled
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: danger
                    ? const [Color(0xFFF43F5E), Color(0xFFE11D48)]
                    : const [Color(0xFF635BFF), Color(0xFF7928CA)],
              ),
        color: disabled ? const Color(0xFFD0D7F7) : null,
        borderRadius: BorderRadius.circular(11),
        boxShadow: disabled
            ? null
            : [
                BoxShadow(
                  color: danger
                      ? const Color(0x33E11D48)
                      : const Color(0x33635BFF),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: disabled ? null : onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy) ...[
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  busy ? busyLabel : label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Luminous 弹窗内带顶部标题的表单字段容器，替代老式骑线浮动标签。
class LuminousFormField extends StatelessWidget {
  /// 构造一个带清晰上置标签的输入字段容器。
  const LuminousFormField({
    super.key,
    required this.label,
    required this.child,
    this.required = false,
    this.helper,
  });

  final String label;
  final Widget child;
  final bool required;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (required)
              const Text(
                '* ',
                style: TextStyle(
                  color: Color(0xFFE11D48),
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: dark ? scheme.onSurface : RelayTheme.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        child,
        if (helper != null && helper!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            helper!,
            style: TextStyle(
              fontSize: 11.5,
              color: dark ? scheme.onSurfaceVariant : RelayTheme.muted,
            ),
          ),
        ],
      ],
    );
  }
}

/// Luminous 下拉菜单选项数据模型。
///
/// 配合 [LuminousDropdownField] 或 [LuminousCompactDropdown] 使用，
/// 在纯白大圆角浮层中为每一项提供柔彩图标方章、主标签与可选副标题。
class LuminousDropdownOption<T> {
  /// 创建一个彩色下拉选项。
  const LuminousDropdownOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon = Icons.tune_rounded,
    this.palette = KeenChatIconPalettes.inbox,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData icon;
  final KeenChatIconPalette palette;
}

/// Luminous 表单级彩色下拉选择框。
///
/// 触发框采用纯白圆角描边卡片与上置标题；点击后弹出与会话菜单一致的
/// 16px 纯白圆角悬浮菜单卡（左侧柔彩图标方章 + 选中态紫靛加粗 + 右侧对勾）。
class LuminousDropdownField<T> extends StatelessWidget {
  /// 创建一个带左侧柔彩图标与悬浮卡片菜单的表单下拉框。
  const LuminousDropdownField({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
    this.hint,
    this.required = false,
    this.enabled = true,
  });

  final T value;
  final List<LuminousDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? label;
  final String? hint;
  final bool required;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    LuminousDropdownOption<T>? current;
    for (final opt in options) {
      if (opt.value == value) {
        current = opt;
        break;
      }
    }
    current ??= options.isNotEmpty ? options.first : null;

    final field = Opacity(
      opacity: enabled ? 1 : 0.55,
      child: PopupMenuButton<T>(
        enabled: enabled && options.isNotEmpty,
        initialValue: value,
        offset: const Offset(0, 46),
        elevation: 12,
        shadowColor: const Color(0x28131B2E),
        color: dark ? scheme.surfaceContainerHigh : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: dark ? scheme.outlineVariant : const Color(0xFFE2E7FF),
          ),
        ),
        menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        onSelected: onChanged,
        itemBuilder: (context) => [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0)
              const PopupMenuDivider(height: 6),
            _buildMenuItem(context, options[i], options[i].value == value),
          ],
        ],
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF1F2430) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: dark ? scheme.outlineVariant : const Color(0xFFE2E7FF),
            ),
          ),
          child: Row(
            children: [
              if (current != null) ...[
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: current.palette.resolvedSoftBg,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(
                    current.icon,
                    size: 14,
                    color: current.palette.foregroundOnSoft,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  current?.label ?? (hint ?? '请选择'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: current != null
                        ? (dark ? Colors.white : RelayTheme.ink)
                        : RelayTheme.muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: dark ? scheme.onSurfaceVariant : RelayTheme.indigo,
              ),
            ],
          ),
        ),
      ),
    );

    if (label == null || label!.isEmpty) return field;
    return LuminousFormField(label: label!, required: required, child: field);
  }

  PopupMenuItem<T> _buildMenuItem(
    BuildContext context,
    LuminousDropdownOption<T> opt,
    bool selected,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PopupMenuItem<T>(
      value: opt.value,
      height: opt.subtitle != null && opt.subtitle!.isNotEmpty ? 48 : 40,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? (dark ? const Color(0xFF232046) : const Color(0xFFF2F3FF))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: opt.palette.resolvedSoftBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                opt.icon,
                size: 14.5,
                color: opt.palette.foregroundOnSoft,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    opt.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RelayTheme.uiText(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? RelayTheme.indigo
                          : (dark ? Colors.white : RelayTheme.ink),
                    ),
                  ),
                  if (opt.subtitle != null && opt.subtitle!.isNotEmpty)
                    Text(
                      opt.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: dark
                            ? Colors.white60
                            : RelayTheme.muted,
                      ),
                    ),
                ],
              ),
            ),
            if (selected)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: RelayTheme.indigo,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Luminous 紧凑胶囊筛选下拉器（用于工具栏、筛选条与日志过滤）。
///
/// 保持小巧紧凑外形，展开时同样弹出与全局一致的柔彩圆角悬浮菜单卡。
class LuminousCompactDropdown<T> extends StatelessWidget {
  /// 创建一个紧凑胶囊彩色下拉器。
  const LuminousCompactDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.tooltip,
    this.maxWidth,
  });

  final T value;
  final List<LuminousDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? tooltip;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    LuminousDropdownOption<T>? current;
    for (final opt in options) {
      if (opt.value == value) {
        current = opt;
        break;
      }
    }
    current ??= options.isNotEmpty ? options.first : null;

    return PopupMenuButton<T>(
      tooltip: tooltip ?? '选择筛选条件',
      initialValue: value,
      offset: const Offset(0, 38),
      elevation: 12,
      shadowColor: const Color(0x28131B2E),
      color: dark ? scheme.surfaceContainerHigh : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: dark ? scheme.outlineVariant : const Color(0xFFE2E7FF),
        ),
      ),
      menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final opt in options)
          PopupMenuItem<T>(
            value: opt.value,
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: opt.value == value
                    ? (dark ? const Color(0xFF232046) : const Color(0xFFF2F3FF))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: opt.palette.resolvedSoftBg,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      opt.icon,
                      size: 13.5,
                      color: opt.palette.foregroundOnSoft,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      opt.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RelayTheme.uiText(
                        fontSize: 12.5,
                        fontWeight: opt.value == value
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: opt.value == value
                            ? RelayTheme.indigo
                            : (dark ? Colors.white : RelayTheme.ink),
                      ),
                    ),
                  ),
                  if (opt.value == value)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: RelayTheme.indigo,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 34,
          maxWidth: maxWidth ?? double.infinity,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: dark ? scheme.surfaceContainerLow : Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: dark ? scheme.outlineVariant : const Color(0xFFE2E7FF),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (current != null) ...[
                KeenChatColorBadge(
                  icon: current.icon,
                  palette: current.palette,
                  size: 20,
                  iconSize: 12,
                  radius: 6,
                  elevated: false,
                ),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  current?.label ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: dark ? Colors.white : RelayTheme.ink,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: dark ? scheme.onSurfaceVariant : RelayTheme.indigo,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 弹出 Luminous 统一风格的确认对话框。
///
/// 用于删除规则、撤回消息、退出登录等二次确认，支持危险操作的玫红主按钮高亮。
Future<bool?> showLuminousConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool danger = false,
  IconData icon = Icons.help_outline_rounded,
}) {
  final palette = danger
      ? KeenChatIconPalettes.enterprise
      : KeenChatIconPalettes.inbox;
  return showDialog<bool>(
    context: context,
    builder: (ctx) => LuminousDialog(
      title: title,
      icon: icon,
      palette: palette,
      width: 420,
      content: Text(
        message,
        style: TextStyle(
          fontSize: 13.5,
          height: 1.6,
          color: Theme.of(ctx).colorScheme.onSurface,
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelLabel),
        ),
        LuminousPrimaryButton(
          label: confirmLabel,
          danger: danger,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
}
