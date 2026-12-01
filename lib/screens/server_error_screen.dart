import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets/message_screen.dart';
import 'capture_screen.dart';

/// The FastAPI backend could not be reached. Separate state from "no face",
/// because the cause and the fix are different.
class ServerErrorScreen extends StatelessWidget {
  const ServerErrorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MessageScreen(
      title: "Can't reach the analysis server",
      message:
          'The app could not contact the prediction service. Check that the '
          'backend is running and your connection is stable, then try again.',
      icon: Icons.cloud_off_outlined,
      warning: true,
      actionLabel: 'Retry',
      detail: kUseMockService ? null : 'Endpoint: $kApiBaseUrl',
      onAction: () {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const CaptureScreen()),
        );
      },
    );
  }
}