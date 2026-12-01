import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const FaceScanApp());
}

class FaceScanApp extends StatelessWidget {
  const FaceScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'FaceScan',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          builder: (context, child) => _PhoneFrame(child: child!),
          home: const HomeScreen(),
        );
      },
    );
  }
}

/// On a desktop browser the app is shown inside a phone-sized frame so the
/// layout is reviewed at the size it ships at, not stretched across a monitor.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({required this.child});

  final Widget child;

  static const double _maxWidth = 400;
  static const double _maxHeight = 880;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    if (screen.width <= 560) return child;

    final p = context.palette;
    final height = math.min(screen.height - 64, _maxHeight);
    final inner = MediaQuery.of(context).copyWith(
      size: Size(_maxWidth, height),
      padding: EdgeInsets.zero,
      viewPadding: EdgeInsets.zero,
      viewInsets: EdgeInsets.zero,
    );

    return ColoredBox(
      color: p.isDark ? const Color(0xFF06090B) : const Color(0xFFDDE3E5),
      child: Center(
        child: Container(
          width: _maxWidth,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: p.isDark ? const Color(0xFF222B30) : const Color(0xFFC3CCD0),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 60,
                offset: const Offset(0, 24),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: MediaQuery(data: inner, child: child),
        ),
      ),
    );
  }
}