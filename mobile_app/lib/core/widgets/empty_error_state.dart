import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_buttons.dart';
import 'status_badge.dart';

class EmptyErrorState extends StatelessWidget {
  const EmptyErrorState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.tone = BadgeTone.neutral,
    this.codeLabel,
    this.primaryActionKey,
    this.primaryActionLabel,
    this.primaryActionIcon,
    this.onPrimaryAction,
    this.secondaryActionKey,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final BadgeTone tone;
  final String? codeLabel;
  final Key? primaryActionKey;
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;
  final VoidCallback? onPrimaryAction;
  final Key? secondaryActionKey;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final colors = switch (tone) {
      BadgeTone.success => semantic.success,
      BadgeTone.warning => semantic.warning,
      BadgeTone.error => semantic.error,
      BadgeTone.info => semantic.info,
      BadgeTone.neutral => semantic.neutral,
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: colors.bg,
                shape: BoxShape.circle,
                border: Border.all(color: colors.border),
              ),
              child: Icon(icon, size: 30, color: colors.fg),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            if (codeLabel != null && codeLabel!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              StatusBadge(
                label: codeLabel!,
                tone: tone,
                monospace: true,
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: semantic.textSecondary,
                  ),
            ),
            if (primaryActionLabel != null && onPrimaryAction != null) ...[
              const SizedBox(height: AppSpacing.xl),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: PrimaryButton(
                  key: primaryActionKey,
                  label: primaryActionLabel!,
                  icon: primaryActionIcon,
                  onPressed: onPrimaryAction,
                ),
              ),
            ],
            if (secondaryActionLabel != null && onSecondaryAction != null) ...[
              const SizedBox(height: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: SecondaryButton(
                  key: secondaryActionKey,
                  label: secondaryActionLabel!,
                  onPressed: onSecondaryAction,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
