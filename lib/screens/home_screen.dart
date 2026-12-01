import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../models/prediction.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/brand_mark.dart';
import 'capture_screen.dart';
import 'no_face_screen.dart';
import 'processing_screen.dart';
import 'result_screen.dart';
import 'server_error_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _pickFromGallery(BuildContext context) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null || !context.mounted) return;

    final bytes = await file.readAsBytes();
    if (!context.mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProcessingScreen(imageBytes: bytes),
      ),
    );
  }

  Future<void> _openCamera(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CaptureScreen()),
    );
  }

  void _toggleTheme() {
    themeMode.value = themeMode.value == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;
  }

  /// Long-press the mark to preview the states that need a real backend or a
  /// blocked camera. Handy on stage, invisible to users.
  void _showDemoStates(BuildContext context) {
    final p = context.palette;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        Widget item(String label, Widget Function() build) {
          return ListTile(
            title: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: context.palette.textPrimary,
              ),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: context.palette.textTertiary,
            ),
            onTap: () {
              Navigator.of(sheetContext).pop();
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => build()),
              );
            },
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              item(
                'Result — sample data',
                () => const ResultScreen(
                  result: PredictionResult(
                    prediction: Prediction(
                      faceDetected: true,
                      gender: 'Male',
                      ageClass: 2,
                    ),
                  ),
                ),
              ),
              item('No face detected', () => const NoFaceScreen()),
              item('Server unreachable', () => const ServerErrorScreen()),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isDark = themeMode.value == ThemeMode.dark;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      GestureDetector(
                        onLongPress: () => _showDemoStates(context),
                        child: BrandMark(size: 76, color: p.accent),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'FaceScan',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Age & gender estimation',
                        style: TextStyle(
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 32),
                      AppButton(
                        label: 'Take Photo',
                        icon: Icons.photo_camera_outlined,
                        onPressed: () => _openCamera(context),
                      ),
                      const SizedBox(height: 10),
                      AppButton(
                        label: 'Choose from Gallery',
                        icon: Icons.image_outlined,
                        filled: false,
                        onPressed: () => _pickFromGallery(context),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Photo is sent to the analysis server\n'
                        'and used only for this prediction.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.65,
                          color: p.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 12,
              child: IconButton(
                onPressed: _toggleTheme,
                tooltip: 'Toggle theme',
                icon: Icon(
                  isDark
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                  size: 20,
                  color: p.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}