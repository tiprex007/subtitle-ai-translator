import 'llm_client.dart';

/// Wraps several single-key LLM clients and rotates to the next key when the
/// current one is rate-limited, throttled or failing with an auth/server
/// error, so a batch run survives individual key limits.
class RotatingKeyClient implements LlmClient {
  RotatingKeyClient({
    required List<String> keys,
    required LlmClient Function(String key) createClient,
  }) : _clients = [
          for (final key in keys)
            if (key.trim().isNotEmpty) createClient(key.trim()),
        ];

  final List<LlmClient> _clients;

  /// Index of the preferred key for the next request.
  int _cursor = 0;

  bool get hasMultipleKeys => _clients.length > 1;

  static bool _isRetriable(int? statusCode) {
    if (statusCode == null) return false;
    if (statusCode == 401 || statusCode == 403 || statusCode == 408) {
      return true;
    }
    if (statusCode == 429) return true;
    return statusCode >= 500;
  }

  Future<T> _roundRobin<T>(
    Future<T> Function(LlmClient client) operation,
  ) async {
    if (_clients.isEmpty) {
      throw const LlmException('No API keys configured for the provider.');
    }
    final n = _clients.length;
    LlmException? lastError;
    for (var i = 0; i < n; i++) {
      final index = (_cursor + i) % n;
      try {
        final result = await operation(_clients[index]);
        _cursor = index;
        return result;
      } on LlmException catch (error) {
        lastError = error;
        if (!_isRetriable(error.statusCode)) rethrow;
      }
    }
    // Every key failed with a retriable error; keep rotating for next call.
    _cursor = (_cursor + 1) % n;
    throw lastError!;
  }

  @override
  Future<List<LlmModel>> listModels() {
    return _roundRobin((client) => client.listModels());
  }

  @override
  Future<ChatResponse> chat({
    required String model,
    required List<ChatMessage> messages,
    double temperature = 0.3,
    int? maxTokens,
  }) {
    return _roundRobin(
      (client) => client.chat(
        model: model,
        messages: messages,
        temperature: temperature,
        maxTokens: maxTokens,
      ),
    );
  }

  @override
  void dispose() {
    for (final client in _clients) {
      client.dispose();
    }
  }
}
