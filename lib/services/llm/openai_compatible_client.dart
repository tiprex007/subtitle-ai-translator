import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'llm_client.dart';

/// OpenAI-compatible chat completions client.
///
/// Works with OpenRouter, 9Router and any endpoint implementing
/// `POST /chat/completions` and `GET /models`.
class OpenAiCompatibleClient implements LlmClient {
  OpenAiCompatibleClient({
    required this.baseUrl,
    required this.apiKey,
    http.Client? httpClient,
    this.maxRetries = 3,
    this.timeout = const Duration(seconds: 120),
  }) : _http = httpClient ?? http.Client();

  final String baseUrl;
  final String apiKey;
  final int maxRetries;
  final Duration timeout;
  final http.Client _http;

  String get _normalizedBaseUrl =>
      baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      };

  @override
  Future<List<LlmModel>> listModels() async {
    final uri = Uri.parse('$_normalizedBaseUrl/models');
    final response = await _withRetry(() => _http.get(uri, headers: _headers));
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final data = body['data'] as List<dynamic>? ?? const [];
    return data
        .map((m) => LlmModel(id: (m['id'] ?? '').toString()))
        .where((m) => m.id.isNotEmpty)
        .toList();
  }

  @override
  Future<ChatResponse> chat({
    required String model,
    required List<ChatMessage> messages,
    double temperature = 0.3,
    int? maxTokens,
  }) async {
    final uri = Uri.parse('$_normalizedBaseUrl/chat/completions');
    final payload = <String, dynamic>{
      'model': model,
      'messages': messages.map((m) => m.toJson()).toList(),
      'temperature': temperature,
      if (maxTokens != null) 'max_tokens': maxTokens,
    };
    final response = await _withRetry(
      () => _http
          .post(uri, headers: _headers, body: jsonEncode(payload))
          .timeout(timeout),
    );
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final choices = body['choices'] as List<dynamic>? ?? const [];
    if (choices.isEmpty) {
      throw const LlmException('Empty response from chat completions.');
    }
    final content = (choices.first['message']?['content'] ?? '').toString();
    final usage = body['usage'];
    int? promptTokens;
    int? completionTokens;
    if (usage is Map<String, dynamic>) {
      promptTokens = usage['prompt_tokens'] as int?;
      completionTokens = usage['completion_tokens'] as int?;
    }
    final responseModel = (body['model'] ?? '').toString();
    return ChatResponse(
      content: content,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      model: responseModel,
    );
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
          final retryAfter = _parseRetryAfter(response.headers['retry-after']);
          await Future<void>.delayed(retryAfter);
          continue;
        }
        throw LlmException(
          'API error (${response.statusCode}): '
          '${_trimmedBody(response.body)}',
          statusCode: response.statusCode,
          retryAfter: _parseRetryAfter(response.headers['retry-after']),
        );
      } on TimeoutException {
        if (attempt <= maxRetries) continue;
        rethrow;
      } on http.ClientException {
        if (attempt <= maxRetries) {
          await Future<void>.delayed(
            Duration(milliseconds: 500 * attempt),
          );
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
    // HTTP-date; fall back to a short delay.
    return const Duration(seconds: 2);
  }

  String _trimmedBody(String body) {
    final t = body.trim();
    return t.length <= 200 ? t : t.substring(0, 200);
  }

  @override
  void dispose() => _http.close();
}
