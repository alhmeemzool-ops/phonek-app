import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';

enum PhoneKStatusTone { success, warning, danger, info, neutral }

class PhoneKPrimaryButton extends StatelessWidget {
  const PhoneKPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label);

    final button = icon != null && !loading
        ? ElevatedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon),
            label: child,
          )
        : ElevatedButton(
            onPressed: loading ? null : onPressed,
            child: child,
          );

    return SizedBox(
      width: expanded ? double.infinity : null,
      child: button,
    );
  }
}

class PhoneKSecondaryButton extends StatelessWidget {
  const PhoneKSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final button = icon == null
        ? OutlinedButton(onPressed: onPressed, child: Text(label))
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon),
            label: Text(label),
          );
    return SizedBox(width: expanded ? double.infinity : null, child: button);
  }
}

class PhoneKSectionTitle extends StatelessWidget {
  const PhoneKSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: PhoneKTypography.sectionTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class PhoneKStatusChip extends StatelessWidget {
  const PhoneKStatusChip({
    super.key,
    required this.label,
    this.tone = PhoneKStatusTone.neutral,
    this.icon,
  });

  final String label;
  final PhoneKStatusTone tone;
  final IconData? icon;

  Color _color(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (tone) {
      case PhoneKStatusTone.success:
        return isDark ? PhoneKColors.darkSuccess : PhoneKColors.success;
      case PhoneKStatusTone.warning:
        return isDark ? PhoneKColors.darkWarning : PhoneKColors.warning;
      case PhoneKStatusTone.danger:
        return isDark ? PhoneKColors.darkDanger : PhoneKColors.danger;
      case PhoneKStatusTone.info:
        return isDark ? PhoneKColors.darkInfo : PhoneKColors.info;
      case PhoneKStatusTone.neutral:
        return isDark ? PhoneKColors.darkTextSecondary : PhoneKColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: PhoneKSpacing.sm,
        vertical: PhoneKSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(PhoneKRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: PhoneKSpacing.xs),
          ],
          Text(
            label,
            style: PhoneKTypography.helper.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class PhoneKEmptyState extends StatelessWidget {
  const PhoneKEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(PhoneKSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: colors.onSurfaceVariant),
            const SizedBox(height: PhoneKSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: PhoneKTypography.sectionTitle.copyWith(
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: PhoneKSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: PhoneKTypography.body.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: PhoneKSpacing.lg),
              PhoneKSecondaryButton(
                label: actionLabel!,
                onPressed: onAction,
                expanded: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
