/// A single transcribed segment with its timing.
class SttSegment {
  const SttSegment({
    required this.index,
    required this.start,
    required this.end,
    required this.text,
  });

  final int index;
  final Duration start;
  final Duration end;
  final String text;
}

/// Raised when speech-to-text fails (network, API error, size limit, ...).
class SttException implements Exception {
  const SttException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
