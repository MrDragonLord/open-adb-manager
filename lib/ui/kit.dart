import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'theme.dart';

export 'package:lucide_icons_flutter/lucide_icons.dart';
export 'package:material_ui/material_ui.dart';

export 'theme.dart';

enum Tone { normal, filled, transparent, danger, accent }

class DeckButton extends StatelessWidget {
  const DeckButton(
    this.label, {
    required this.onPressed,
    this.icon,
    this.tone = Tone.normal,
    this.height = 38,
    this.leading = false,
    this.trailing,
    this.padding = 13,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Tone tone;
  final double height;
  final bool leading;
  final Widget? trailing;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    final foreground = switch (tone) {
      Tone.filled => c.onAccent,
      Tone.danger => c.danger,
      Tone.accent => c.accent,
      _ => c.text,
    };

    final background = switch (tone) {
      Tone.filled => c.accent,
      Tone.transparent => Colors.transparent,
      Tone.accent => c.tint,
      Tone.danger => c.danger.withValues(alpha: .10),
      Tone.normal => c.layer,
    };

    return SizedBox(
      height: height,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: tone == Tone.transparent ? Colors.transparent : c.layer,
          disabledForegroundColor: c.muted.withValues(alpha: .66),
          minimumSize: Size(0, height),
          padding: EdgeInsets.symmetric(horizontal: padding),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: tone == Tone.normal ? BorderSide(color: c.border) : BorderSide.none,
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 13,
            letterSpacing: -.12,
          ),
        ),
        child: Row(
          mainAxisAlignment: leading ? MainAxisAlignment.start : MainAxisAlignment.center,
          mainAxisSize: leading ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17),
              const SizedBox(width: 8),
            ],
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class IconAction extends StatelessWidget {
  const IconAction(
    this.icon,
    this.hint,
    this.onPressed, {
    this.color,
    this.size = 18,
    this.extent = 34,
    super.key,
  });

  final IconData icon;
  final String hint;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;
  final double extent;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: extent,
      child: IconButton(
        tooltip: hint,
        iconSize: size,
        style: IconButton.styleFrom(
          foregroundColor: color ?? context.colors.soft,
          hoverColor: context.colors.hover,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: Icon(icon),
        onPressed: onPressed,
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
    this.radius = 14,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Material(
      color: color ?? c.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.border),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(this.title, {this.icon, this.trailing, super.key});

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: context.colors.accent),
          const SizedBox(width: 9),
        ],
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: context.colors.text,
              fontWeight: FontWeight.w600,
              fontSize: 14,
              letterSpacing: -.15,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class BadgeText extends StatelessWidget {
  const BadgeText(this.label, {this.color, this.dot = false, super.key});

  final String label;
  final Color? color;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.colors.accent;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: ink.withValues(alpha: .12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot) ...[
              Icon(Icons.circle, size: 6, color: ink),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ink),
            ),
          ],
        ),
      ),
    );
  }
}

class Choice<T> extends StatelessWidget {
  const Choice({
    required this.values,
    required this.name,
    required this.onChanged,
    this.value,
    this.placeholder = '',
    this.icon,
    this.child,
    this.enabled = true,
    super.key,
  });

  final List<T> values;
  final T? value;
  final String Function(T) name;
  final IconData Function(T)? icon;
  final String placeholder;
  final ValueChanged<T> onChanged;
  final Widget? child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = enabled && values.isNotEmpty;

    return PopupMenuButton<T>(
      enabled: active,
      initialValue: value,
      tooltip: '',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 5),
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final option in values)
          PopupMenuItem(
            value: option,
            height: 38,
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon!(option), size: 16, color: c.soft),
                  const SizedBox(width: 10),
                ],
                Flexible(child: Text(name(option))),
                if (value == option) ...[
                  const SizedBox(width: 14),
                  Icon(LucideIcons.check, size: 15, color: c.accent),
                ],
              ],
            ),
          ),
      ],
      child:
          child ??
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.canvas,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value == null ? placeholder : name(value as T),
                    style: TextStyle(
                      color: active && value != null ? c.text : c.muted,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(LucideIcons.chevronDown, size: 16, color: c.muted),
              ],
            ),
          ),
    );
  }
}

class Note extends StatelessWidget {
  const Note(this.text, {this.warning = false, super.key});

  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = warning ? c.warning : c.soft;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            warning ? LucideIcons.triangleAlert : LucideIcons.info,
            color: color,
            size: 16,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, height: 1.5, color: color)),
        ),
      ],
    );
  }
}

class ToggleLine extends StatelessWidget {
  const ToggleLine(this.title, this.value, this.onChanged, {this.hint, super.key});

  final String title;
  final String? hint;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                  ),
                  if (hint != null) ...[
                    const SizedBox(height: 4),
                    Text(hint!, style: TextStyle(color: c.soft, fontSize: 12)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            SizedBox(
              width: 42,
              height: 24,
              child: FittedBox(
                child: Switch(value: value, onChanged: onChanged),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Sheet extends StatelessWidget {
  const Sheet({
    required this.title,
    required this.child,
    this.actions = const [],
    this.width = 480,
    this.icon,
    super.key,
  });

  final String title;
  final Widget child;
  final double width;
  final IconData? icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Dialog(
      insetPadding: const EdgeInsets.all(28),
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 19, 16, 16),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: c.accent, size: 21),
                    const SizedBox(width: 11),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconAction(LucideIcons.x, context.s.close, () => Navigator.pop(context)),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: SizedBox(width: double.infinity, child: child),
              ),
            ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 10, runSpacing: 8, children: actions),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        width: 410,
        content: Text(message, maxLines: 3, overflow: TextOverflow.ellipsis),
      ),
    );
}

Future<void> copy(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));

  if (context.mounted) {
    toast(context, context.s.copied);
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required Widget body,
  required String action,
  bool danger = false,
  IconData? icon,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => Sheet(
      title: title,
      icon: icon,
      actions: [
        DeckButton(context.s.cancel, onPressed: () => Navigator.pop(context, false)),
        DeckButton(
          action,
          tone: danger ? Tone.danger : Tone.filled,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
      child: body,
    ),
  );

  return answer ?? false;
}

IconData actionIcon(PackageAction action) => switch (action) {
  PackageAction.disable => LucideIcons.circlePause,
  PackageAction.enable => LucideIcons.circlePlay,
  PackageAction.uninstall => LucideIcons.trash2,
  PackageAction.restore => LucideIcons.undo2,
  PackageAction.export => LucideIcons.download,
  PackageAction.stop => LucideIcons.circleStop,
  PackageAction.clear => LucideIcons.eraser,
  PackageAction.launch => LucideIcons.play,
  PackageAction.details => LucideIcons.smartphone,
};
