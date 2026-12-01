import 'dart:typed_data';

/// The five age buckets the PCVK model was trained to predict.
///
/// Order matters: it is the label order used by the classifier
/// (0–12, 13–24, 25–29, 30–39, 40+).
const List<String> kAgeRanges = <String>[
  '0–12',
  '13–24',
  '25–29',
  '30–39',
  '40+',
];

/// A single prediction returned by the analysis pipeline.
///
/// Mirrors the JSON the FastAPI backend is meant to return, e.g.
/// `{"face_detected": true, "gender": "Male", "age_class": 2}`.
class Prediction {
  const Prediction({
    required this.faceDetected,
    required this.gender,
    required this.ageClass,
  });

  /// False when the Haar cascade found nothing to classify.
  final bool faceDetected;

  /// "Male" or "Female".
  final String gender;

  /// Index into [kAgeRanges].
  final int ageClass;

  String get ageRange => kAgeRanges[ageClass.clamp(0, kAgeRanges.length - 1)];

  factory Prediction.fromJson(Map<String, dynamic> json) {
    return Prediction(
      faceDetected: json['face_detected'] as bool? ?? true,
      gender: (json['gender'] as String?) ?? 'Unknown',
      ageClass: (json['age_class'] as num?)?.toInt() ?? 0,
    );
  }

  static const noFace = Prediction(
    faceDetected: false,
    gender: '',
    ageClass: 0,
  );
}

/// Result handed to the result screen together with the photo it came from.
class PredictionResult {
  const PredictionResult({required this.prediction, this.imageBytes});

  final Prediction prediction;

  /// The face photo that was analysed, if available.
  final Uint8List? imageBytes;
}