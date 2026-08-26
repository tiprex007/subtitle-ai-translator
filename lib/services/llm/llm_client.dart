/// A single chat message in an LLM conversation.
class ChatMessage {
  const ChatMessage({required this.role, required this.content});

  final String role;
  final String content;

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

/// Response from a chat completion call.
class ChatResponse {
  const ChatResponse({
    required this.content,
    this.promptTokens,
    this.completionTokens,
    this.model = '',
  });

  final String content;
  final int? promptTokens;
  final int? completionTokens;
  final String model;

  bool get hasUsage => promptTokens != null && completionTokens != null;
}

/// A model exposed by the endpoint (from `GET /models`).
class LlmModel {
  const LlmModel({required this.id});

  final String id;

  @override
  bool operator ==(Object other) => other is LlmModel && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => id;
}

/// Generic error raised by an LLM client.
class LlmException implements Exception {
  const LlmException(this.message, {this.statusCode, this.retryAfter});

  final String message;
  final int? statusCode;
  final Duration? retryAfter;

  bool get isRateLimited => statusCode == 429;

  bool get isServerError => (statusCode ?? 0) >= 500;

  @override
  String toString() => 'LlmException($statusCode: $message)';
}

/// Client for an OpenAI-compatible chat completions API.
abstract class LlmClient {
  /// Lists models available at the configured endpoint.
  Future<List<LlmModel>> listModels();

  /// Sends a chat request and returns the assistant reply.
  Future<ChatResponse> chat({
    required String model,
    required List<ChatMessage> messages,
    double temperature = 0.3,
    int? maxTokens,
  });

  void dispose();
}
