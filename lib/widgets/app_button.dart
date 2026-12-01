import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The two button styles from the mockup: filled primary and outlined ghost.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.filled = true,
    this.height = 52,
    this.iconSize = 19,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool filled;
  final double height;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = filled ? p.onAccent : p.textPrimary;

    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Icon(icon, size: iconSize, color: fg),
        const SizedBox(width: 9),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      ],
    );

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: filled
          ? BorderSide.none
          : BorderSide(color: p.border),
    );

    return SizedBox(
      width: double.infinity,
      height: height,
      child: Material(
        color: filled ? p.accent : p.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Center(child: child),
        ),
      ),
    );
  }
}