import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';

/// 管理表单共用布局：基于 [LuminousDialog] 统一渲染新版圆角极光顶栏与渐变按钮。
class ConsoleFormDialog extends StatelessWidget {
  const ConsoleFormDialog(
      {super.key,
      required this.title,
      required this.description,
      required this.child,
      required this.onSubmit,
      this.busy = false,
      this.error,
      this.submitLabel = '保存',
      this.icon = Icons.edit_outlined,
      this.palette = KeenChatIconPalettes.inbox,
      this.width = 640});
  final String title, description, submitLabel;
  final Widget child;
  final VoidCallback onSubmit;
  final bool busy;
  final String? error;
  final IconData icon;
  final KeenChatIconPalette palette;
  final double width;

  @override
  Widget build(BuildContext context) {
    return LuminousDialog(
      title: title,
      subtitle: description,
      icon: icon,
      palette: palette,
      error: error,
      width: width,
      busy: busy,
      content: child,
      actions: [
        OutlinedButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        LuminousPrimaryButton(
          label: submitLabel,
          busy: busy,
          onPressed: onSubmit,
        ),
      ],
    );
  }
}

class ConsoleField extends StatelessWidget {
  const ConsoleField(this.label,
      {super.key, required this.child, this.required = false});
  final String label;
  final Widget child;
  final bool required;
  @override
  Widget build(BuildContext context) =>
      LuminousFormField(label: label, required: required, child: child);
}

class ConsoleFormGrid extends StatelessWidget {
  const ConsoleFormGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final columns = constraints.maxWidth >= 540 ? 2 : 1;
        return Wrap(spacing: 20, runSpacing: 20, children: [
          for (final child in children)
            SizedBox(
                width: (constraints.maxWidth - (columns - 1) * 20) / columns,
                child: child)
        ]);
      });
}

class ConsoleFormSection extends StatelessWidget {
  const ConsoleFormSection(this.title, {super.key, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        child,
      ]);
}
