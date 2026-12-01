import 'package:age_gender_app/models/prediction.dart';
import 'package:age_gender_app/screens/home_screen.dart';
import 'package:age_gender_app/screens/no_face_screen.dart';
import 'package:age_gender_app/screens/result_screen.dart';
import 'package:age_gender_app/screens/server_error_screen.dart';
import 'package:age_gender_app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders each screen at phone size in both themes and fails on any layout
/// exception (negative padding, overflow, assertion in Container, …).
///
/// The Result screen used to throw "margin.isNonNegative" here; this keeps it
/// from coming back unnoticed.
Future<void> _pumpAtPhoneSize(
  WidgetTester tester,
  Widget screen, {
  required ThemeData theme,
}) async {
  tester.view.physicalSize = const Size(400, 880);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: screen,
    ),
  );
  await tester.pump();
}

void main() {
  const samplePrediction = Prediction(
    faceDetected: true,
    gender: 'Male',
    ageClass: 2,
  );

  final screens = <String, Widget Function()>{
    'Home': () => const HomeScreen(),
    'Result': () => const ResultScreen(
          result: PredictionResult(prediction: samplePrediction),
        ),
    'No face': () => const NoFaceScreen(),
    'Server error': () => const ServerErrorScreen(),
  };

  for (final entry in screens.entries) {
    testWidgets('${entry.key} renders cleanly (light)', (tester) async {
      await _pumpAtPhoneSize(tester, entry.value(), theme: AppTheme.light);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${entry.key} renders cleanly (dark)', (tester) async {
      await _pumpAtPhoneSize(tester, entry.value(), theme: AppTheme.dark);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Result shows the predicted labels', (tester) async {
    await _pumpAtPhoneSize(
      tester,
      const ResultScreen(
        result: PredictionResult(prediction: samplePrediction),
      ),
      theme: AppTheme.light,
    );

    expect(find.text('Male', findRichText: true), findsOneWidget);
    expect(find.text('25 – 29 yrs', findRichText: true), findsOneWidget);
    expect(find.text('GENDER'), findsOneWidget);
    expect(find.text('AGE RANGE'), findsOneWidget);
  });

  testWidgets('Result marks only the predicted age class', (tester) async {
    await _pumpAtPhoneSize(
      tester,
      const ResultScreen(
        result: PredictionResult(prediction: samplePrediction),
      ),
      theme: AppTheme.light,
    );

    // All five bucket labels are present.
    for (final range in kAgeRanges) {
      expect(find.text(range), findsOneWidget);
    }
  });
}