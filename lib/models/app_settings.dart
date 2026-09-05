import 'dart:convert';

/// Default endpoint for OpenAI-compatible providers.
const String defaultBaseUrl = 'https://openrouter.ai/api/v1';

/// Default free model known to translate well into Persian. Free endpoints
/// are occasionally rate-limited upstream, so several API keys can be added
/// in Settings to rotate around limits.
const String defaultModel = 'minimax/minimax-m3:free';

/// Application settings for API access and translation behaviour.
class AppSettings {
  const AppSettings({
    this.baseUrl = defaultBaseUrl,
    this.apiKey = '',
    this.apiKeys = const [],
    this.model = defaultModel,
    this.sourceLanguage = '',
    this.targetLanguage = 'fa',
    this.maxTokensPerChunk = 1000,
    this.modelContextTokens = 8000,
    this.temperature = 0.3,
    this.maxRetries = 3,
    this.requestTimeoutSeconds = 120,
    this.promptRatePerMillion = 0.0,
    this.completionRatePerMillion = 0.0,
    this.sttModel = 'whisper-1',
    this.sttLanguage = '',
  });

  final String baseUrl;
  final String apiKey;
  final String model;
  final String sourceLanguage;
  final String targetLanguage;
  final int maxTokensPerChunk;
  final int modelContextTokens;
  final double temperature;
  final int maxRetries;
  final int requestTimeoutSeconds;
  final double promptRatePerMillion;
  final double completionRatePerMillion;

  /// Speech-to-text model used by the video/audio transcribe flow.
  final String sttModel;

  /// Optional ISO 639-1 code for speech-to-text; empty means auto-detect.
  final String sttLanguage;

  /// All configured API keys for the provider, in priority order. [apiKey]
  /// mirrors the first key so existing single-key code keeps working.
  final List<String> apiKeys;

  bool get isConfigured =>
      baseUrl.isNotEmpty && apiKey.isNotEmpty && model.isNotEmpty;

  /// Ordered, de-duplicated list of usable keys (falls back to [apiKey]).
  List<String> get allKeys {
    final seen = <String>{};
    final result = <String>[];
    void push(String raw) {
      final k = raw.trim();
      if (k.isNotEmpty && seen.add(k)) result.add(k);
    }

    push(apiKey);
    for (final k in apiKeys) {
      push(k);
    }
    return result;
  }

  AppSettings copyWith({
    String? baseUrl,
    String? apiKey,
    List<String>? apiKeys,
    String? model,
    String? sourceLanguage,
    String? targetLanguage,
    int? maxTokensPerChunk,
    int? modelContextTokens,
    double? temperature,
    int? maxRetries,
    int? requestTimeoutSeconds,
    double? promptRatePerMillion,
    double? completionRatePerMillion,
    String? sttModel,
    String? sttLanguage,
  }) {
    var keys = apiKeys;
    if (keys == null && apiKey != null) {
      keys = [apiKey];
    }
    keys ??= allKeys;
    keys = keys
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList(growable: false);
    return AppSettings(
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: keys.isNotEmpty ? keys.first : '',
      apiKeys: keys,
      model: model ?? this.model,
      sourceLanguage: sourceLanguage ?? this.sourceLanguage,
      targetLanguage: targetLanguage ?? this.targetLanguage,
      maxTokensPerChunk: maxTokensPerChunk ?? this.maxTokensPerChunk,
      modelContextTokens:
          modelContextTokens ?? this.modelContextTokens,
      temperature: temperature ?? this.temperature,
      maxRetries: maxRetries ?? this.maxRetries,
      requestTimeoutSeconds:
          requestTimeoutSeconds ?? this.requestTimeoutSeconds,
      promptRatePerMillion:
          promptRatePerMillion ?? this.promptRatePerMillion,
      completionRatePerMillion:
          completionRatePerMillion ?? this.completionRatePerMillion,
      sttModel: sttModel ?? this.sttModel,
      sttLanguage: sttLanguage ?? this.sttLanguage,
    );
  }

  Map<String, dynamic> toJson() {
    final keys = allKeys;
    return {
      'baseUrl': baseUrl,
      'apiKey': keys.isNotEmpty ? keys.first : '',
      'apiKeys': keys,
      'model': model,
      'sourceLanguage': sourceLanguage,
      'targetLanguage': targetLanguage,
      'maxTokensPerChunk': maxTokensPerChunk,
      'modelContextTokens': modelContextTokens,
      'temperature': temperature,
      'maxRetries': maxRetries,
      'requestTimeoutSeconds': requestTimeoutSeconds,
      'promptRatePerMillion': promptRatePerMillion,
      'completionRatePerMillion': completionRatePerMillion,
      'sttModel': sttModel,
      'sttLanguage': sttLanguage,
    };
  }

  /// A value is "missing" when not present or blank, so the OpenRouter
  /// defaults (base URL and model) are applied even for installs that
  /// previously stored empty settings.
  static String _defaulted(dynamic raw, String fallback) {
    final value = raw as String? ?? '';
    return value.trim().isEmpty ? fallback : value.trim();
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final storedKeys = json['apiKeys'];
    List<String> keys = const [];
    if (storedKeys is List) {
      keys = storedKeys
          .map((k) => k.toString().trim())
          .where((k) => k.isNotEmpty)
          .toList(growable: false);
    }
    final legacy = (json['apiKey'] as String? ?? '').trim();
    if (keys.isEmpty && legacy.isNotEmpty) keys = [legacy];
    return AppSettings(
      baseUrl: _defaulted(json['baseUrl'], defaultBaseUrl),
      apiKey: keys.isNotEmpty ? keys.first : '',
      apiKeys: keys,
      model: _defaulted(json['model'], defaultModel),
      sourceLanguage: json['sourceLanguage'] as String? ?? '',
      targetLanguage: _defaulted(json['targetLanguage'], 'fa'),
      maxTokensPerChunk: json['maxTokensPerChunk'] as int? ?? 1000,
      modelContextTokens: json['modelContextTokens'] as int? ?? 8000,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.3,
      maxRetries: json['maxRetries'] as int? ?? 3,
      requestTimeoutSeconds:
          json['requestTimeoutSeconds'] as int? ?? 120,
      promptRatePerMillion:
          (json['promptRatePerMillion'] as num?)?.toDouble() ?? 0.0,
      completionRatePerMillion:
          (json['completionRatePerMillion'] as num?)?.toDouble() ?? 0.0,
      sttModel: json['sttModel'] as String? ?? 'whisper-1',
      sttLanguage: json['sttLanguage'] as String? ?? '',
    );
  }

  @override
  String toString() => 'AppSettings(${jsonEncode(toJson())})';
}
