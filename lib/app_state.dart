import 'package:flutter/material.dart';

import 'services/prediction_service.dart';

/// Flip to a real [ApiPredictionService] once the backend in `backend/` is
/// running (see `model/README.md`).
///
/// The base URL can be overridden at build time, so a phone can point at the
/// PC's LAN address without editing this file:
///
/// ```
/// flutter run --dart-define=API_BASE_URL=http://192.168.68.213:8000
/// ```
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8000',
);
const bool kUseMockService = false;

final PredictionService predictionService = kUseMockService
    ? MockPredictionService()
    : const ApiPredictionService(baseUrl: kApiBaseUrl);

/// Theme mode for the whole app, toggled from the home screen.
final ValueNotifier<ThemeMode> themeMode =
    ValueNotifier<ThemeMode>(ThemeMode.light);