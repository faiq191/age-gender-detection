import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/prediction.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/screen_header.dart';
import 'capture_screen.dart';

/// The outcome screen: exactly two facts (gender, age range) with the photo
/// they were derived from. No invented confidence numbers.
class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.result});

  final PredictionResult result;

  void _scanAnother(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const CaptureScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final prediction = result.prediction;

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _DetectedFace(imageBytes: result.imageBytes),
                    const SizedBox(height: 4),
                    _Field(
                      label: 'Gender',
                      value: prediction.gender,
                    ),
                    _Field(
                      label: 'Age range',
                      value: prediction.ageRange.replaceAll('–', ' – '),
                      unit: 'yrs',
                      ageClass: prediction.ageClass,
                      bottomBorder: true,
                    ),
                    const Spacer(),
                    AppButton(
                      label: 'Scan Another',
                      icon: Icons.photo_camera_outlined,
                      onPressed: () => _scanAnother(context),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Estimate only. Not suitable for identity or age '
                      'verification.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.5,
                        height: 1.6,
                        color: p.textTertiary,
                      ),
                    ),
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

class _DetectedFace extends StatelessWidget {
  const _DetectedFace({required this.imageBytes});

  final Uint8List? imageBytes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bytes = imageBytes;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: <Widget>[
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: p.surface2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: bytes != null
                ? Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) =>
                        Icon(Icons.person, color: p.textTertiary),
                  )
                : Icon(Icons.person_outline, color: p.textTertiary),
          ),
          const SizedBox(width: 13),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Detected face',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Analyzed just now',
                style: TextStyle(
                  fontSize: 11,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.value,
    this.unit,
    this.ageClass,
    this.bottomBorder = false,
  });

  final String label;
  final String value;
  final String? unit;
  final int? ageClass;

  /// Closes the group on the last field so lines never double up.
  final bool bottomBorder;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 15),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: p.border),
          bottom: bottomBorder ? BorderSide(color: p.border) : BorderSide.none,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 1.26,
              fontWeight: FontWeight.w600,
              color: p.textTertiary,
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              text: value,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: p.textPrimary,
              ),
              children: <InlineSpan>[
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: p.textPrimary.withValues(alpha: 0.55),
                    ),
                  ),
              ],
            ),
          ),
          if (ageClass != null) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                for (var i = 0; i < kAgeRanges.length; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: i == kAgeRanges.length - 1 ? 0 : 3,
                      ),
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == ageClass ? p.accent : p.surface2,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: <Widget>[
                for (final range in kAgeRanges)
                  Expanded(
                    child: Text(
                      range,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9,
                        color: p.textTertiary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}