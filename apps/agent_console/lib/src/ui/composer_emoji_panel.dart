import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/util/web_emoji_font.dart';
import 'package:tongyu_agent_console/src/theme.dart';

/// 坐席端输入框表情面板。结构与访客端悬浮表情面板保持一致，点击表情后直接插入光标位置。
class ComposerEmojiPanel extends StatefulWidget {
  const ComposerEmojiPanel({super.key, required this.onPick});

  /// 选中表情后的回调，传入对应的 Emoji 字符。
  final ValueChanged<String> onPick;

  @override
  State<ComposerEmojiPanel> createState() => _ComposerEmojiPanelState();
}

class _ComposerEmojiPanelState extends State<ComposerEmojiPanel> {
  int _tab = 0;

  /// 常用高频表情快捷行，固定展示于面板顶部以便坐席单手快速插入。
  static const _frequent = ['😀', '😊', '😂', '👍', '🙏', '❤️', '🎉', '🚀'];

  /// 表情分类标签，顺序与访客端悬浮面板一致：笑脸、手势、商务、庆祝。
  static const _tabs = ['笑脸', '手势', '商务', '庆祝'];

  static const _groups = <List<String>>[
    [
      '😀',
      '😃',
      '😄',
      '😁',
      '😆',
      '😅',
      '😂',
      '🤣',
      '😊',
      '🙂',
      '🙃',
      '😉',
      '😌',
      '😍',
      '🥰',
      '😘',
      '😋',
      '😛',
      '😜',
      '🤪',
      '🤔',
      '🤭',
      '🤫',
      '🫡',
    ],
    [
      '👍',
      '👎',
      '👏',
      '🙌',
      '👐',
      '🤝',
      '🙏',
      '💪',
      '👌',
      '✌️',
      '🤞',
      '🤟',
      '🤘',
      '🤙',
      '👋',
      '🤚',
      '✋',
      '🖐️',
      '👊',
      '✊',
      '🤛',
      '🤜',
      '🙋',
      '🫶',
    ],
    [
      '😎',
      '🤩',
      '🥳',
      '😏',
      '😒',
      '😔',
      '😢',
      '😭',
      '😤',
      '😠',
      '😡',
      '🤯',
      '😳',
      '🥺',
      '😱',
      '😨',
      '😰',
      '😥',
      '😓',
      '🤗',
      '🥱',
      '😴',
      '😷',
      '🤒',
    ],
    [
      '❤️',
      '🧡',
      '💛',
      '💚',
      '💙',
      '💜',
      '🖤',
      '🤍',
      '💕',
      '💖',
      '💯',
      '✅',
      '🎉',
      '🎊',
      '🎁',
      '🌹',
      '🌸',
      '☀️',
      '🌈',
      '⭐',
      '🔥',
      '☕',
      '🍰',
      '🎈',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final emojis = _groups[_tab];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E1F24) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? const Color(0xFF3A3D46) : const Color(0xFFE2E7FF),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '😊 常用表情符号',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: dark ? Colors.white : const Color(0xFF131B2E),
                  ),
                ),
                const Text(
                  '点击直接插入',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF8F959E),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF161821) : RelayTheme.canvasLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '经常使用',
                    style: TextStyle(fontSize: 11, color: Color(0xFF8F959E)),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (final emoji in _frequent)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => widget.onPick(emoji),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Center(
                                child: Text(
                                  emoji,
                                  style: withWebEmojiFallback(
                                    const TextStyle(fontSize: 20, height: 1),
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
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i == _tabs.length - 1 ? 0 : 6),
                      child: Material(
                        color: _tab == i
                            ? (dark
                                ? RelayTheme.blue.withValues(alpha: 0.22)
                                : const Color(0xFFEEF0FF))
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _tab = i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Center(
                              child: Text(
                                _tabs[i],
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: _tab == i
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  height: 1.2,
                                  color: _tab == i
                                      ? RelayTheme.blue
                                      : (dark
                                          ? const Color(0xFFE8EAEF)
                                          : const Color(0xFF646A73)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: emojis.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
                childAspectRatio: 1.05,
              ),
              itemBuilder: (context, index) {
                final emoji = emojis[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onPick(emoji),
                  child: Center(
                    child: Text(
                      emoji,
                      style: withWebEmojiFallback(
                        const TextStyle(fontSize: 20, height: 1),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 桌面表情浮层。贴在按钮上方，盖住消息区，不把输入区撑高。
class ComposerEmojiPopover extends StatelessWidget {
  const ComposerEmojiPopover({
    super.key,
    required this.info,
    required this.tapGroup,
    required this.onDismiss,
    required this.onPick,
  });

  final OverlayChildLayoutInfo info;

  /// 和表情按钮同一个 [TapRegion] 组，点按钮收起时不会被当成点到外面。
  final Object tapGroup;
  final VoidCallback onDismiss;
  final ValueChanged<String> onPick;

  static const _width = 340.0;
  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final origin =
        MatrixUtils.getAsTranslation(info.childPaintTransform) ?? Offset.zero;
    final overlay = info.overlaySize;
    var left = origin.dx;
    if (left + _width > overlay.width - 12) {
      left = overlay.width - _width - 12;
    }
    if (left < 12) left = 12;

    final placeAbove = origin.dy >= 160;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final panel = Material(
      elevation: 12,
      shadowColor: const Color(0x24131B2E),
      surfaceTintColor: Colors.transparent,
      color: dark ? const Color(0xFF1E1F24) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: dark ? const Color(0xFF3A3D46) : const Color(0xFFE2E7FF),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: _width,
        child: ComposerEmojiPanel(onPick: onPick),
      ),
    );

    return Positioned(
      left: left,
      width: _width,
      bottom: placeAbove ? overlay.height - origin.dy + _gap : null,
      top: placeAbove ? null : origin.dy + info.childSize.height + _gap,
      child: TapRegion(
        groupId: tapGroup,
        onTapOutside: (_) => onDismiss(),
        child: panel,
      ),
    );
  }
}
