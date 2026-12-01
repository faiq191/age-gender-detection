import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/prediction.dart';

/// Thrown when the analysis backend cannot be reached or answers badly.
class ServerException implements Exception {
  ServerException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Sends a photo to the model and returns a [Prediction].
abstract class PredictionService {
  Future<Prediction> predict(Uint8List imageBytes);
}

/// Talks to the FastAPI backend described in the PCVK report.
///
/// The backend expects a multipart POST to `/predict` and answers with JSON:
/// ```json
/// { "face_detected": true, "gender": "Male", "age_class": 2 }
/// ```
/// When `face_detected` is false the app shows the "no face" state.
class ApiPredictionService implements PredictionService {
  const ApiPredictionService({
    required this.baseUrl,
    this.timeout = const Duration(seconds: 20),
  });

  final String baseUrl;
  final Duration timeout;

  @override
  Future<Prediction> predict(Uint8List imageBytes) async {
    final uri = Uri.parse('$baseUrl/predict');
    try {
      final request = http.MultipartRequest('POST', uri)
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            imageBytes,
            filename: 'photo.jpg',
          ),
        );

      final streamed = await request.send().timeout(timeout);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode != 200) {
        throw ServerException('Server responded ${response.statusCode}.');
      }

      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) {
        throw ServerException('Unexpected response from server.');
      }
      return Prediction.fromJson(body);
    } on ServerException {
      rethrow;
    } catch (e) {
      throw ServerException('Could not reach the analysis server.');
    }
  }
}

/// Stand-in used while the backend is not wired up yet.
///
/// It waits like a real request would and returns a plausible label, so the
/// whole flow (capture → processing → result) can be demoed end-to-end.
/// Every value it produces is sample data — never present it as a real
/// measurement.
class MockPredictionService implements PredictionService {
  MockPredictionService({Random? random}) : _random = random ?? Random();

  final Random _random;

  @override
  Future<Prediction> predict(Uint8List imageBytes) async {
    // The Keras pipeline takes a moment; keep the processing state visible.
    await Future<void>.delayed(const Duration(milliseconds: 1400));

    return Prediction(
      faceDetected: true,
      gender: _random.nextBool() ? 'Male' : 'Female',
      ageClass: _random.nextInt(kAgeRanges.length),
    );
  }
}