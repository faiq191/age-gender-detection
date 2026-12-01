import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A compact back button used in the app bar slot.
class BackTile extends StatelessWidget {
  const BackTile({super.key, required this.onTap, this.surface = true});

  final VoidCallback onTap;

  /// Whether to paint the tile background (false on top of the camera).
  final bool surface;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: surface ? p.surface : Colors.black.withValues(alpha: 0.32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: surface ? p.border : Colors.white.withValues(alpha: 0.22),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            Icons.chevron_left_rounded,
            size: 20,
            color: surface ? p.textPrimary : Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Header row: optional back tile, centred title, optional trailing widget.
///
/// The empty slots keep the title optically centred, as in the mockup.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: <Widget>[
          if (onBack != null)
            BackTile(onTap: onBack!)
          else
            const SizedBox(width: 32),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
          ),
          trailing ?? const SizedBox(width: 32),
        ],
      ),
    );
  }
}