import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';

/// 顶栏声音状态轻量化分体按钮。
///
/// 常态（开启）保持透明无框的中性图标态以减轻顶栏视觉堆叠，静音态以柔和玫红底色
/// 与简短提示标签醒目提醒；宽屏支持左区一键切换静音/开启、右区打开播报设置弹窗。
class MessageSoundPillButton extends StatelessWidget {
  /// 创建一个顶栏声音状态分体按钮。
  ///
  /// [enabled] 控制当前提示音开启或静音状态，[onToggleEnabled] 为一键切换回调，
  /// [onOpenSettings] 打开完整的播报音色与桌面通知设置弹窗。
  const MessageSoundPillButton({
    super.key,
    required this.enabled,
    required this.onToggleEnabled,
    required this.onOpenSettings,
    this.tooltip,
  });

  final bool enabled;
  final VoidCallback onToggleEnabled;
  final VoidCallback onOpenSettings;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 600;

    final bg = enabled
        ? Colors.transparent
        : (dark ? const Color(0xFF3B121D) : const Color(0xFFFFF1F2));
    final fg = enabled
        ? (dark
            ? theme.colorScheme.onSurfaceVariant
            : const Color(0xFF475569))
        : (dark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C));
    final dividerColor = enabled
        ? theme.colorScheme.outlineVariant.withAlpha(140)
        : (dark
            ? const Color(0xFFF43F5E).withAlpha(90)
            : const Color(0xFFFECDD3));
    final hoverColor = theme.colorScheme.onSurface.withAlpha(12);

    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, _, __) {
        return Tooltip(
          message: tooltip ??
              (enabled
                  ? AppLocale.tr('提示音已开启 · 点击快速静音，右侧调音色',
                      'Sound alerts on · tap to mute or configure')
                  : AppLocale.tr('提示音已静音 · 点击开启，右侧调音色',
                      'Sound alerts muted · tap to enable or configure')),
          child: Material(
            color: Colors.transparent,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 30,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    borderRadius: compact
                        ? BorderRadius.circular(8)
                        : const BorderRadius.horizontal(
                            left: Radius.circular(8),
                          ),
                    hoverColor: hoverColor,
                    onTap: compact ? onOpenSettings : onToggleEnabled,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: 7,
                        right: compact ? 7 : 6,
                        top: 5,
                        bottom: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          KeenChatVectorIcon(
                            glyph: enabled
                                ? KeenChatGlyph.soundOn
                                : KeenChatGlyph.soundMuted,
                            color: fg,
                            size: 16.5,
                            strokeWidth: 1.85,
                            duotoneOpacity: enabled ? 0.14 : 0.24,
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
                  if (!compact) ...[
                    Container(
                      width: 1,
                      height: 12,
                      color: dividerColor,
                    ),
                    InkWell(
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(8),
                      ),
                      hoverColor: hoverColor,
                      onTap: onOpenSettings,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: 5,
                          right: 6,
                          top: 5,
                          bottom: 5,
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          size: 13.5,
                          color: fg.withAlpha(enabled ? 190 : 230),
                        ),
                      ),
                    ),
                  ],
                ],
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
  const MessageSoundCard(
      {super.key,
      required this.enabled,
      required this.choice,
      required this.onEnabled,
      required this.onChoice,
      required this.onTest,
      this.onTestInAppPush,
      this.status});
  final bool enabled;
  final String choice;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<String> onChoice;
  final VoidCallback onTest;

  /// 可选：点一下模拟一条站内弹窗提醒。为 null 时不显示该按钮。
  final VoidCallback? onTestInAppPush;
  final String? status;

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
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: colors.primary.withOpacity(.09),
                      borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.notifications_active_outlined,
                      color: colors.primary)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('消息声音',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(enabled ? '已开启 · 收到新消息时播放' : '已关闭 · 开启后可选择提醒方式',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant)),
                  ])),
              Switch(value: enabled, onChanged: onEnabled),
            ]),
            const SizedBox(height: 20),
            Text('提醒方式', style: theme.textTheme.labelLarge),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, constraints) {
              final width = constraints.maxWidth >= 560
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;
              return Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: options.map((option) {
                    final selected = option.$1 == choice;
                    return SizedBox(
                        width: width,
                        child: Opacity(
                          opacity: enabled ? 1 : .45,
                          child: Material(
                            color: selected
                                ? colors.primary.withOpacity(.07)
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
                              onTap: enabled ? () => onChoice(option.$1) : null,
                              child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(children: [
                                    Icon(option.$4,
                                        size: 22,
                                        color: selected
                                            ? colors.primary
                                            : colors.onSurfaceVariant),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text(option.$2,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600)),
                                          const SizedBox(height: 4),
                                          Text(option.$3,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                      color: colors
                                                          .onSurfaceVariant)),
                                        ])),
                                    const SizedBox(width: 8),
                                    Icon(
                                        selected
                                            ? Icons.check_circle
                                            : Icons.circle_outlined,
                                        size: 20,
                                        color: selected
                                            ? colors.primary
                                            : colors.outlineVariant),
                                  ])),
                            ),
                          ),
                        ));
                  }).toList());
            }),
            const SizedBox(height: 16),
            Wrap(spacing: 10, runSpacing: 10, children: [
              FilledButton.tonalIcon(
                  onPressed: enabled ? onTest : null,
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text('试听当前提醒')),
              if (onTestInAppPush != null)
                OutlinedButton.icon(
                    onPressed: onTestInAppPush,
                    icon: const Icon(Icons.notifications_active_outlined,
                        size: 18),
                    label: const Text('测试弹窗提醒')),
            ]),
            if (status != null)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(status!, style: theme.textTheme.bodySmall)),
            const SizedBox(height: 12),
            Text('设置自动保存 · 连续消息合并提醒\n首次使用请先点击页面；语音不可用时自动使用铃声。',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant, height: 1.6)),
          ]),
    );
  }
}
