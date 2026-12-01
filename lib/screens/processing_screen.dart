import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/prediction.dart';
import '../services/prediction_service.dart';
import '../theme/app_theme.dart';
import '../widgets/screen_header.dart';
import 'no_face_screen.dart';
import 'result_screen.dart';
import 'server_error_screen.dart';

/// Shows the analysed face and the real pipeline stages while the request is
/// in flight, then hands off to the result.
class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen>
    with TickerProviderStateMixin {
  static const _steps = <String>[
    'Face detected',
    'Extracting HOG + LBP features',
    'Predicting gender & age range',
  ];

  int _step = 1;

  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  )..repeat(reverse: true);

  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..forward();

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _wait(int ms) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  Future<void> _run() async {
    await _wait(900);
    if (!mounted) return;
    setState(() => _step = 2);

    try {
      final prediction = await predictionService.predict(widget.imageBytes);
      await _wait(450);
      if (!mounted) return;

      if (!prediction.faceDetected) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const NoFaceScreen()),
        );
        return;
      }

      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ResultScreen(
            result: PredictionResult(
              prediction: prediction,
              imageBytes: widget.imageBytes,
            ),
          ),
        ),
      );
    } on ServerException {
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const ServerErrorScreen()),
      );
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            children: <Widget>[
              ScreenHeader(
                title: 'Processing',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _FaceCrop(
                      imageBytes: widget.imageBytes,
                      scan: _scan,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Analyzing face…',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Detected face sent to model',
                      style: TextStyle(
                        fontSize: 11,
                        color: p.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: 210,
                      child: Column(
                        children: <Widget>[
                          for (var i = 0; i < _steps.length; i++)
                            _StepRow(
                              label: _steps[i],
                              index: i,
                              current: _step,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _ProgressBar(animation: _progress),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FaceCrop extends StatelessWidget {
  const _FaceCrop({required this.imageBytes, required this.scan});

  final Uint8List imageBytes;
  final Animation<double> scan;

  static const double _size = 150;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
        boxShadow: p.isDark
            ? null
            : <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.memory(
            imageBytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => Container(
              color: p.surface2,
              child: Icon(
                Icons.broken_image_outlined,
                color: p.textTertiary,
              ),
            ),
          ),
          CustomPaint(painter: _GridPainter()),
          AnimatedBuilder(
            animation: scan,
            builder: (_, _) {
              return Positioned(
                left: 0,
                right: 0,
                top: 4 + scan.value * (_size - 8),
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    color: p.accent,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: p.accent.withValues(alpha: 0.7),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final dx = size.width * i / 4;
      final dy = size.height * i / 4;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), paint);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => false;
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.label,
    required this.index,
    required this.current,
  });

  final String label;
  final int index;
  final int current;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = index < current;
    final now = index == current;

    final Color bg;
    final Color fg;
    final Widget mark;

    if (done) {
      bg = p.accent;
      fg = p.onAccent;
      mark = Icon(Icons.check_rounded, size: 10, color: fg);
    } else if (now) {
      bg = p.accentSoft;
      fg = p.accent;
      mark = Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
      );
    } else {
      bg = p.surface2;
      fg = p.textTertiary;
      mark = Text(
        '${index + 1}',
        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w600, color: fg),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        children: <Widget>[
          Container(
            width: 15,
            height: 15,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: now ? Border.all(color: p.accent) : null,
            ),
            child: mark,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: (done || now) ? FontWeight.w500 : FontWeight.w400,
                color: (done || now) ? p.textPrimary : p.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 210,
      height: 5,
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(4),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: animation,
        builder: (_, _) => FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: 0.15 + 0.75 * animation.value,
          child: Container(color: p.accent),
        ),
      ),
    );
  }
}