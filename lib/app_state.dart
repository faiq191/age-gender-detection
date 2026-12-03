import 'package:flutter/material.dart';

import 'services/prediction_service.dart';

/// Flip to a real [ApiPredictionService] once the backend in `backend/` is
/// running (see `model/README.md`).
///
/// Set `kApiBaseUrl` to e.g. `http://127.0.0.1:8000` and change [kUseMockService]
/// to false. Nothing else in the app needs to change.
const String kApiBaseUrl = 'http://127.0.0.1:8000';
const bool kUseMockService = false;

final PredictionService predictionService = kUseMockService
    ? MockPredictionService()
    : const ApiPredictionService(baseUrl: kApiBaseUrl);

/// Theme mode for the whole app, toggled from the home screen.
final ValueNotifier<ThemeMode> themeMode =
    ValueNotifier<ThemeMode>(ThemeMode.light);