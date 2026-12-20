import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

enum BadgeTone { neutral, info, success, warning, error }

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = BadgeTone.neutral,
    this.icon,
    this.showDot = false,
    this.monospace = false,
  });

  final String label;
  final BadgeTone tone;
  final IconData? icon;
  final bool showDot;
  final bool monospace;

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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: colors.solid,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: colors.fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.fg,
                fontFamily: monospace ? 'monospace' : null,
                letterSpacing: monospace ? 0.2 : 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
