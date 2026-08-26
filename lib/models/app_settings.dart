import 'dart:convert';

/// Application settings for API access and translation behaviour.
class AppSettings {
  const AppSettings({
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.sourceLanguage = '',
    this.targetLanguage = 'fa',
    this.maxTokensPerChunk = 1000,
    this.modelContextTokens = 8000,
    this.temperature = 0.3,
    this.maxRetries = 3,
    this.requestTimeoutSeconds = 120,
    this.promptRatePerMillion = 0.0,
    this.completionRatePerMillion = 0.0,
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

  bool get isConfigured =>
      baseUrl.isNotEmpty && apiKey.isNotEmpty && model.isNotEmpty;

  AppSettings copyWith({
    String? baseUrl,
    String? apiKey,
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
  }) {
    return AppSettings(
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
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
    );
  }

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'apiKey': apiKey,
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
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      baseUrl: json['baseUrl'] as String? ?? '',
      apiKey: json['apiKey'] as String? ?? '',
      model: json['model'] as String? ?? '',
      sourceLanguage: json['sourceLanguage'] as String? ?? '',
      targetLanguage: json['targetLanguage'] as String? ?? 'fa',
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
    );
  }

  @override
  String toString() => 'AppSettings(${jsonEncode(toJson())})';
}
