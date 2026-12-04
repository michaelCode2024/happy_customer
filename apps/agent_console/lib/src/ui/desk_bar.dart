import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';

/// 工作台顶栏轻提示条色调。声音通知、版本更新、待接待共用这一组件。
enum DeskBarTone { amber, info }

/// 工作台顶部 Luminous 浅紫磨砂圆角轻提示卡片。
///
/// 替代传统整行通栏警告条，保持画布呼吸感与浅紫紫靛视觉统一。
class DeskBar extends StatelessWidget {
  const DeskBar({
    super.key,
    required this.message,
    required this.tone,
    this.detail,
    this.messageKey,
    this.actionLabel,
    this.actionKey,
    this.onAction,
    this.onClose,
    this.busy = false,
  });

  final String message;
  final String? detail;
  final Key? messageKey;
  final DeskBarTone tone;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;
  final VoidCallback? onClose;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final action = actionLabel;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
        decoration: BoxDecoration(
          gradient: dark
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFF2F3FF), Color(0xFFFFFFFF)],
                ),
          color: dark ? Theme.of(context).colorScheme.surfaceContainerHigh : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: dark
                ? Theme.of(context).colorScheme.outlineVariant
                : const Color(0xFFE2E7FF),
          ),
          boxShadow: dark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x0E635BFF),
                    blurRadius: 12,
                    offset: Offset(0, 3),
                  ),
                ],
        ),
        child: Row(
          children: [
            KeenChat3dGlassIcon(
              asset: tone == DeskBarTone.amber
                  ? KeenChat3dAsset.bellNotify
                  : KeenChat3dAsset.aiSparkle,
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    key: messageKey,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: dark ? Colors.white : RelayTheme.ink,
                    ),
                  ),
                  if (detail != null && detail!.isNotEmpty)
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: dark
                            ? Colors.white70
                            : RelayTheme.muted,
                      ),
                    ),
                ],
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: busy
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xFF635BFF), Color(0xFF7928CA)],
                        ),
                  color: busy ? const Color(0xFFD0D7F7) : null,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: actionKey,
                    borderRadius: BorderRadius.circular(999),
                    onTap: busy ? null : onAction,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      child: Text(
                        busy ? '正在打开…' : action,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (onClose != null) ...[
              const SizedBox(width: 2),
              IconButton(
                tooltip: '不再提示',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 26, height: 26),
                iconSize: 15,
                color: RelayTheme.muted,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
