import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 顶栏声音状态单图标按钮。
///
/// 常态（开启）保持透明无框的单枚中性声波图标以保持顶栏极简；静音态以柔和玫红底色
/// 与简短「静音」标签醒目提醒。点击打开声音开关与播报音色设置弹窗，长按可快速静音/开启。
class MessageSoundPillButton extends StatelessWidget {
  /// 创建一个顶栏声音状态单图标按钮。
  ///
  /// [enabled] 控制当前提示音开启或静音状态，[onToggleEnabled] 为快捷切换回调，
  /// [onOpenSettings] 打开完整的播报开关、音色与桌面通知设置弹窗。
  const MessageSoundPillButton({
    super.key,
    required this.enabled,
    required this.onToggleEnabled,
    required this.onOpenSettings,
    this.tooltip,
    this.mobileToolbar = false,
  });

  final bool enabled;
  final VoidCallback onToggleEnabled;
  final VoidCallback onOpenSettings;
  final String? tooltip;
  final bool mobileToolbar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    if (mobileToolbar) {
      return IconButton(
        tooltip: enabled ? '声音提醒已开启，长按静音' : '已静音，长按开启声音',
        onPressed: onOpenSettings,
        onLongPress: onToggleEnabled,
        icon: Icon(enabled ? Icons.volume_up_outlined : Icons.volume_off_outlined,
            size: 24, color: enabled ? theme.colorScheme.onSurface : theme.colorScheme.error),
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      );
    }

    final bg = enabled
        ? Colors.transparent
        : (dark ? const Color(0xFF3B121D) : const Color(0xFFFFF1F2));
    final fg = enabled
        ? (dark
            ? theme.colorScheme.onSurfaceVariant
            : const Color(0xFF475569))
        : (dark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C));

    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, _, __) {
        return Tooltip(
          message: tooltip ??
              (enabled
                  ? AppLocale.tr('提示音已开启 · 点击调整开关或音色',
                      'Sound alerts on · tap to mute or configure')
                  : AppLocale.tr('提示音已静音 · 点击开启或调整音色',
                      'Sound alerts muted · tap to enable or configure')),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              hoverColor: theme.colorScheme.onSurface.withAlpha(12),
              onTap: onOpenSettings,
              onLongPress: onToggleEnabled,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 30,
                padding: EdgeInsets.symmetric(horizontal: enabled ? 0 : 8),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (enabled)
                      const KeenChat3dGlassIcon(
                        asset: KeenChat3dAsset.soundAlert,
                        size: 30,
                      )
                    else
                      KeenChatVectorIcon(
                        glyph: KeenChatGlyph.soundMuted,
                        color: fg,
                        size: 16.5,
                        strokeWidth: 1.85,
                        duotoneOpacity: 0.24,
                      ),
                    if (!enabled) ...[
                      const SizedBox(width: 4),
                      Text(
                        AppLocale.tr('静音', 'Muted'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: fg,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 网页与客户端共用选择界面，提醒播放和存储仍由各端处理。
class MessageSoundCard extends StatelessWidget {
  /// 创建一个消息声音提醒设置卡片。
  ///
  /// [frameless] 为 true 时隐藏最外层边框与白底容器，用于直接内嵌在其它设置卡片内部。
  const MessageSoundCard({
    super.key,
    required this.enabled,
    required this.choice,
    required this.onEnabled,
    required this.onChoice,
    required this.onTest,
    this.onTestInAppPush,
    this.status,
    this.frameless = false,
    this.loading = false,
  });
  final bool enabled;
  final String choice;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<String> onChoice;
  final VoidCallback onTest;

  /// 可选：点一下模拟一条站内弹窗提醒。为 null 时不显示该按钮。
  final VoidCallback? onTestInAppPush;
  final String? status;

  /// 是否省略外层卡片边框与白底容器。
  final bool frameless;

  /// 开关异步保存期间展示滑块内部微旋转 Loading。
  final bool loading;

  static const options = [
    ('sender', '播报发送者', '张先生给你发来了新消息', Icons.record_voice_over_outlined),
    ('tone', '经典提示音', '简短铃声，轻量提醒', Icons.music_note_outlined),
    ('message', '新消息播报', '你有新的消息来了', Icons.chat_bubble_outline),
    ('customer', '客户消息播报', '有客户消息，请及时查看', Icons.support_agent_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            KeenChatColorBadge(
              icon: Icons.notifications_active_outlined,
              glyph: KeenChatGlyph.soundOn,
              palette: KeenChatIconPalettes.inbox,
              size: frameless ? 32 : 36,
              iconSize: frameless ? 16 : 18,
              radius: 9,
              elevated: false,
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('消息声音',
                      style: (frameless
                              ? theme.textTheme.titleSmall
                              : theme.textTheme.titleMedium)
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(enabled ? '已开启 · 收到新消息时播放' : '已关闭 · 开启后可选择提醒方式',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant)),
                ])),
            LuminousLoadingSwitch(
              value: enabled,
              loading: loading,
              onChanged: onEnabled,
            ),
          ]),
          SizedBox(height: frameless ? 14 : 20),
          Text('提醒方式', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth >= 480
                ? (constraints.maxWidth - 10) / 2
                : constraints.maxWidth;
            return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: options.map((option) {
                  final selected = option.$1 == choice;
                  return SizedBox(
                      width: width,
                      child: Opacity(
                        opacity: enabled ? 1 : .45,
                        child: Material(
                          color: selected
                              ? colors.primary.withValues(alpha: .07)
                              : colors.surface,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                  color: selected
                                      ? colors.primary
                                      : colors.outlineVariant,
                                  width: selected ? 1.5 : 1)),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            splashFactory: NoSplash.splashFactory,
                            splashColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            hoverColor: colors.primary.withValues(alpha: .04),
                            onTap: enabled ? () => onChoice(option.$1) : null,
                            child: Padding(
                                padding: EdgeInsets.all(frameless ? 11 : 14),
                                child: Row(children: [
                                  Icon(option.$4,
                                      size: frameless ? 19 : 22,
                                      color: selected
                                          ? colors.primary
                                          : colors.onSurfaceVariant),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(option.$2,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                    fontSize:
                                                        frameless ? 13 : 14,
                                                    fontWeight:
                                                        FontWeight.w600)),
                                        const SizedBox(height: 3),
                                        Text(option.$3,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                    fontSize:
                                                        frameless ? 11.5 : 12,
                                                    color: colors
                                                        .onSurfaceVariant)),
                                      ])),
                                  const SizedBox(width: 8),
                                  Icon(
                                      selected
                                          ? Icons.check_circle
                                          : Icons.circle_outlined,
                                      size: 18,
                                      color: selected
                                          ? colors.primary
                                          : colors.outlineVariant),
                                ])),
                          ),
                        ),
                      ));
                }).toList());
          }),
          SizedBox(height: frameless ? 12 : 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.tonalIcon(
                onPressed: enabled ? onTest : null,
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text('试听当前提醒')),
            if (onTestInAppPush != null)
              OutlinedButton.icon(
                  onPressed: onTestInAppPush,
                  icon:
                      const Icon(Icons.notifications_active_outlined, size: 18),
                  label: const Text('测试弹窗提醒')),
          ]),
          if (status != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(status!, style: theme.textTheme.bodySmall)),
          const SizedBox(height: 10),
          Text('设置自动保存 · 连续消息合并提醒\n首次使用请先点击页面；语音不可用时自动使用铃声。',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant, height: 1.55)),
        ]);
    if (frameless) return content;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant)),
      child: content,
    );
  }
}
