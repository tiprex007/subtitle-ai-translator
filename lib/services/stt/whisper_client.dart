import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../models/stt.dart';

/// OpenAI Whisper-compatible speech-to-text client.
///
/// Uploads an audio/video file to `<baseUrl>/audio/transcriptions` and parses
/// the `verbose_json` response into timed segments.
class WhisperClient {
  WhisperClient({
    required this.baseUrl,
    required this.apiKey,
    http.Client? httpClient,
    this.maxRetries = 3,
    this.timeout = const Duration(seconds: 300),
    this.maxFileBytes = 25 * 1024 * 1024,
  }) : _http = httpClient ?? http.Client();

  final String baseUrl;
  final String apiKey;
  final int maxRetries;
  final Duration timeout;

  /// Whisper's documented upload limit is 25 MB.
  final int maxFileBytes;
  final http.Client _http;

  String get _normalizedBaseUrl =>
      baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;

  /// Transcribes [filePath] and returns timed segments.
  ///
  /// [language] is an optional ISO 639-1 code (e.g. `en`, `fa`); when null or
  /// empty the model auto-detects the language.
  Future<List<SttSegment>> transcribe({
    required String filePath,
    required String model,
    String? language,
  }) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw const SttException('File not found.');
    }
    final size = await file.length();
    if (size > maxFileBytes) {
      throw SttException(
        'File is ${(_mb(size))} MB which exceeds the ${(_mb(maxFileBytes))} MB '
        'upload limit. Use a shorter clip or compress the audio first.',
      );
    }

    final uri = Uri.parse('$_normalizedBaseUrl/audio/transcriptions');

    Future<http.Response> send() async {
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll({
        'Authorization': 'Bearer $apiKey',
      });
      request.fields['model'] = model;
      request.fields['response_format'] = 'verbose_json';
      if (language != null && language.isNotEmpty) {
        request.fields['language'] = language;
      }
      request.files.add(await http.MultipartFile.fromPath('file', filePath));
      final streamed = await _http.send(request).timeout(timeout);
      return http.Response.fromStream(streamed);
    }

    final response = await _withRetry(send);
    final json = _decodeBody(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SttException(
        'API error (${response.statusCode}): ${_trimmed(json['error']?.toString() ?? response.body)}',
        statusCode: response.statusCode,
      );
    }

    return _parseSegments(json);
  }

  List<SttSegment> _parseSegments(Map<String, dynamic> json) {
    final raw = json['segments'] as List<dynamic>?;
    if (raw != null && raw.isNotEmpty) {
      final result = <SttSegment>[];
      for (var i = 0; i < raw.length; i++) {
        final s = raw[i];
        if (s is! Map) continue;
        final text = (s['text'] ?? '').toString().trim();
        if (text.isEmpty) continue;
        final start = ((s['start'] as num?)?.toDouble() ?? 0);
        final end = ((s['end'] as num?)?.toDouble() ?? 0);
        result.add(SttSegment(
          index: i,
          start: Duration(milliseconds: (start * 1000).round()),
          end: Duration(milliseconds: (end * 1000).round()),
          text: text,
        ));
      }
      if (result.isNotEmpty) return result;
    }

    // Fallback for providers that only return the joined text.
    final text = (json['text'] ?? '').toString().trim();
    if (text.isEmpty) {
      throw const SttException('Empty transcription result.');
    }
    return [
      SttSegment(
        index: 0,
        start: Duration.zero,
        end: Duration.zero,
        text: text,
      ),
    ];
  }

  Map<String, dynamic> _decodeBody(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw SttException(
        'API error (${response.statusCode}): ${_trimmed(response.body)}',
        statusCode: response.statusCode,
      );
    }
  }

  Future<http.Response> _withRetry(
    Future<http.Response> Function() action,
  ) async {
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        final response = await action();
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response;
        }
        if ((response.statusCode == 429 || response.statusCode >= 500) &&
            attempt <= maxRetries) {
          await Future<void>.delayed(
            _parseRetryAfter(response.headers['retry-after']),
          );
          continue;
        }
        return response;
      } on TimeoutException {
        if (attempt <= maxRetries) continue;
        rethrow;
      } on SocketException {
        if (attempt <= maxRetries) {
          await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
          continue;
        }
        rethrow;
      } on http.ClientException {
        if (attempt <= maxRetries) {
          await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
          continue;
        }
        rethrow;
      }
    }
  }

  Duration _parseRetryAfter(String? header) {
    if (header == null) return const Duration(seconds: 2);
    final seconds = int.tryParse(header.trim());
    if (seconds != null) {
      return Duration(seconds: seconds.clamp(0, 30));
    }
    return const Duration(seconds: 2);
  }

  String _trimmed(String body) {
    final t = body.trim();
    return t.length <= 200 ? t : t.substring(0, 200);
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  void dispose() => _http.close();
}
