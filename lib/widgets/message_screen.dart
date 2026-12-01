import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_button.dart';
import 'screen_header.dart';

/// Shared layout for the flow's terminal states (no face found, server down).
class MessageScreen extends StatelessWidget {
  const MessageScreen({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    required this.actionLabel,
    required this.onAction,
    this.warning = false,
    this.secondaryAction,
    this.detail,
  });

  final String title;
  final String message;
  final IconData icon;
  final String actionLabel;
  final VoidCallback onAction;

  /// Uses an amber tint instead of the accent, for recoverable errors.
  final bool warning;
  final Widget? secondaryAction;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tint = warning
        ? (p.isDark ? const Color(0xFFF0A868) : const Color(0xFFB26A00))
        : p.accent;
    final tintSurface = warning
        ? (p.isDark ? const Color(0xFF2A2320) : const Color(0xFFFBF1E4))
        : p.accentSoft;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            children: <Widget>[
              ScreenHeader(
                title: 'Result',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 74,
                          height: 74,
                          decoration: BoxDecoration(
                            color: tintSurface,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, size: 32, color: tint),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 240),
                          child: Text(
                            message,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.6,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: 190,
                          child: AppButton(
                            label: actionLabel,
                            icon: Icons.refresh_rounded,
                            height: 50,
                            onPressed: onAction,
                          ),
                        ),
                        if (secondaryAction != null) ...<Widget>[
                          const SizedBox(height: 6),
                          secondaryAction!,
                        ],
                        if (detail != null) ...<Widget>[
                          const SizedBox(height: 16),
                          Text(
                            detail!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: p.textTertiary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}