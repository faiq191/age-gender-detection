import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/app_theme.dart';
import '../widgets/screen_header.dart';
import 'processing_screen.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

enum _CameraStatus { starting, ready, denied, unavailable }

class _CaptureScreenState extends State<CaptureScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _controller;
  _CameraStatus _status = _CameraStatus.starting;
  String? _errorDetail;
  bool _busy = false;

  late final AnimationController _arc = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() {
      _status = _CameraStatus.starting;
      _errorDetail = null;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _status = _CameraStatus.unavailable);
        return;
      }

      // Prefer the front camera: this is a selfie flow.
      final selected = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _status = _CameraStatus.ready;
      });
      _arc.repeat();
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied = e.code == 'CameraAccessDenied' ||
          e.code == 'CameraAccessDeniedWithoutPrompt' ||
          e.code == 'CameraAccessRestricted';
      setState(() {
        _status = denied ? _CameraStatus.denied : _CameraStatus.unavailable;
        _errorDetail = e.description ?? e.code;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _CameraStatus.unavailable;
        _errorDetail = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _arc.dispose();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _shutter() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _busy) return;

    setState(() => _busy = true);
    try {
      final shot = await controller.takePicture();
      final bytes = await shot.readAsBytes();
      if (!mounted) return;
      await _goToProcessing(bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not take the photo: $e')),
      );
    }
  }

  Future<void> _fromGallery() async {
    // No imageQuality: the picker re-encodes to JPEG when it is set, which
    // blurs small faces before the detector ever sees them.
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    await _goToProcessing(bytes);
  }

  Future<void> _goToProcessing(Uint8List bytes) async {
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ProcessingScreen(imageBytes: bytes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    switch (_status) {
      case _CameraStatus.starting:
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 16),
              Text(
                'Starting camera…',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        );
      case _CameraStatus.denied:
        return _Unavailable(
          icon: Icons.no_photography_outlined,
          title: 'Camera access is blocked',
          message:
              'FaceScan needs the camera to capture a face. Allow camera '
              'access in your browser or system settings, then try again.',
          detail: _errorDetail,
          onRetry: _start,
          onGallery: _fromGallery,
        );
      case _CameraStatus.unavailable:
        return _Unavailable(
          icon: Icons.videocam_off_outlined,
          title: 'No camera available',
          message:
              'No camera was found on this device. You can still choose a '
              'photo from your gallery.',
          detail: _errorDetail,
          onRetry: _start,
          onGallery: _fromGallery,
        );
      case _CameraStatus.ready:
        return _buildViewfinder();
    }
  }

  Widget _buildViewfinder() {
    final p = context.palette;
    final controller = _controller!;
    final size = MediaQuery.sizeOf(context);
    final ratio = controller.value.aspectRatio;

    // The camera frame is shown whole (contain), never cropped. `videoRect` is
    // therefore the exact area that will be photographed, and the guide oval
    // is placed inside it instead of floating on the screen.
    final videoWidth = math.min(size.width, size.height * ratio);
    final videoHeight = videoWidth / ratio;
    final videoRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: videoWidth,
      height: videoHeight,
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Camera feed, whole frame.
        Positioned.fromRect(
          rect: videoRect,
          child: CameraPreview(controller),
        ),

        // Dimming veil + face guide + progress arc.
        AnimatedBuilder(
          animation: _arc,
          builder: (_, _) => CustomPaint(
            painter: _ViewfinderPainter(
              t: _arc.value,
              accent: p.accent,
              scrim: p.scrim,
              videoRect: videoRect,
            ),
          ),
        ),

        // Instruction.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(60, 12, 60, 0),
              child: Text(
                'Fill the oval with your face.\n'
                'Hold still and face the light.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  height: 1.5,
                  shadows: <Shadow>[
                    Shadow(blurRadius: 6, color: Colors.black87),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Back + gallery.
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                BackTile(
                  surface: false,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                _RoundIconTile(
                  icon: Icons.photo_library_outlined,
                  onTap: _fromGallery,
                ),
              ],
            ),
          ),
        ),

        // Status chips + shutter.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Colors.transparent, Color(0x99000000)],
                ),
              ),
              child: Row(
                children: <Widget>[
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _StatusChip(label: 'Fill the oval'),
                      SizedBox(height: 6),
                      _StatusChip(label: 'Hold still', warn: true),
                    ],
                  ),
                  const Spacer(),
                  _ShutterButton(busy: _busy, onTap: _shutter),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoundIconTile extends StatelessWidget {
  const _RoundIconTile({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 17, color: Colors.white),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, this.warn = false});

  final String label;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: warn ? const Color(0xFFFACC15) : const Color(0xFF4ADE80),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 62,
        height: 62,
        decoration: BoxDecoration(
          color: busy ? Colors.white70 : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.35),
            width: 4,
          ),
        ),
        child: busy
            ? const Padding(
                padding: EdgeInsets.all(18),
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Color(0xFF0F766E),
                ),
              )
            : null,
      ),
    );
  }
}

/// Failure state for the camera, with a gallery fallback.
class _Unavailable extends StatelessWidget {
  const _Unavailable({
    required this.icon,
    required this.title,
    required this.message,
    required this.onRetry,
    required this.onGallery,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? detail;
  final VoidCallback onRetry;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Container(
      color: p.bg,
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: BackTile(onTap: () => Navigator.of(context).maybePop()),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 32, color: p.accent),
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
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.6,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: 190,
                        child: _TealButton(
                          label: 'Try Again',
                          icon: Icons.refresh_rounded,
                          onTap: onRetry,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: onGallery,
                        child: Text(
                          'Choose from gallery instead',
                          style: TextStyle(
                            fontSize: 12,
                            color: p.accent,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (detail != null) ...<Widget>[
                        const SizedBox(height: 14),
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
    );
  }
}

class _TealButton extends StatelessWidget {
  const _TealButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 50,
      child: Material(
        color: p.accent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 18, color: p.onAccent),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.onAccent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints the dimming veil outside the face oval, the oval outline and the
/// rotating readiness arc. Mirrors the production face-capture pattern.
class _ViewfinderPainter extends CustomPainter {
  _ViewfinderPainter({
    required this.t,
    required this.accent,
    required this.scrim,
    required this.videoRect,
  });

  final double t;
  final Color accent;
  final Color scrim;

  /// The area actually covered by the camera frame (contain, never cropped).
  final Rect videoRect;

  @override
  void paint(Canvas canvas, Size size) {
    // The backend crops a square box around the face with 10% padding. Guide
    // the user with that same square, inscribed with a face-shaped oval
    // (width/height ≈ 0.76). Filling the oval ≈ the framing the model saw
    // during training.
    final square = math.min(videoRect.width, videoRect.height) * 0.72;
    final rect = Rect.fromCenter(
      center: videoRect.center,
      width: square * 0.76,
      height: square,
    );

    // Dim everything except the oval.
    final veil = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addOval(rect),
    );
    canvas.drawPath(veil, Paint()..color = scrim);

    // Oval outline.
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withValues(alpha: 0.92),
    );

    // Rotating arc: readiness feedback.
    final start = -math.pi / 2 + t * 2 * math.pi;
    canvas.drawArc(
      rect,
      start,
      1.15,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );
  }

  @override
  bool shouldRepaint(_ViewfinderPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.accent != accent ||
      oldDelegate.videoRect != videoRect;
}