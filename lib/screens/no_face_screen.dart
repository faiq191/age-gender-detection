import 'package:flutter/material.dart';

import '../widgets/message_screen.dart';
import 'capture_screen.dart';

/// The Haar cascade found nothing to classify. Distinct from a connection
/// problem: the photo, not the network, was the issue.
class NoFaceScreen extends StatelessWidget {
  const NoFaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MessageScreen(
      title: 'No face detected',
      message:
          'The photo did not contain a detectable face. Try a clear, '
          'front-facing photo with good lighting.',
      icon: Icons.sentiment_dissatisfied_outlined,
      warning: true,
      actionLabel: 'Try Again',
      onAction: () {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const CaptureScreen()),
        );
      },
    );
  }
}