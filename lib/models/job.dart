/// Lifecycle state of a translation job.
enum JobStatus { pending, running, paused, done, failed }

/// Lifecycle state of a single chunk within a job.
enum ChunkStatus { pending, translating, done, failed }

/// A file queued for translation.
class TranslationJob {
  const TranslationJob({
    this.id,
    required this.title,
    required this.sourcePath,
    this.format = 'srt',
    this.status = JobStatus.pending,
    required this.settingsJson,
    this.glossaryJson,
    this.createdAt,
    this.updatedAt,
  });

  final int? id;
  final String title;
  final String sourcePath;
  final String format;
  final JobStatus status;
  final String settingsJson;
  final String? glossaryJson;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  TranslationJob copyWith({
    int? id,
    String? title,
    String? sourcePath,
    String? format,
    JobStatus? status,
    String? settingsJson,
    String? glossaryJson,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TranslationJob(
      id: id ?? this.id,
      title: title ?? this.title,
      sourcePath: sourcePath ?? this.sourcePath,
      format: format ?? this.format,
      status: status ?? this.status,
      settingsJson: settingsJson ?? this.settingsJson,
      glossaryJson: glossaryJson ?? this.glossaryJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Persisted per-chunk state used for resume.
class ChunkRecord {
  const ChunkRecord({
    this.id,
    required this.jobId,
    required this.index,
    required this.startCue,
    required this.endCue,
    this.status = ChunkStatus.pending,
    this.sourceText = '',
    this.translation,
    this.memoryNote,
    this.usageJson,
    this.updatedAt,
  });

  final int? id;
  final int jobId;
  final int index;
  final int startCue;
  final int endCue;
  final ChunkStatus status;
  final String sourceText;
  final String? translation;
  final String? memoryNote;
  final String? usageJson;
  final DateTime? updatedAt;

  bool get isDone => status == ChunkStatus.done;

  ChunkRecord copyWith({
    int? id,
    int? jobId,
    int? index,
    int? startCue,
    int? endCue,
    ChunkStatus? status,
    String? sourceText,
    String? translation,
    String? memoryNote,
    String? usageJson,
    DateTime? updatedAt,
  }) {
    return ChunkRecord(
      id: id ?? this.id,
      jobId: jobId ?? this.jobId,
      index: index ?? this.index,
      startCue: startCue ?? this.startCue,
      endCue: endCue ?? this.endCue,
      status: status ?? this.status,
      sourceText: sourceText ?? this.sourceText,
      translation: translation ?? this.translation,
      memoryNote: memoryNote ?? this.memoryNote,
      usageJson: usageJson ?? this.usageJson,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Token usage reported by (or estimated for) a single API call.
class TokenUsage {
  const TokenUsage({
    required this.promptTokens,
    required this.completionTokens,
    this.totalTokens = 0,
  });

  final int promptTokens;
  final int completionTokens;
  final int totalTokens;

  factory TokenUsage.zero() =>
      const TokenUsage(promptTokens: 0, completionTokens: 0);

  TokenUsage operator +(TokenUsage other) => TokenUsage(
        promptTokens: promptTokens + other.promptTokens,
        completionTokens: completionTokens + other.completionTokens,
        totalTokens: totalTokens + other.totalTokens,
      );

  Map<String, dynamic> toJson() => {
        'promptTokens': promptTokens,
        'completionTokens': completionTokens,
        'totalTokens': totalTokens,
      };

  factory TokenUsage.fromJson(Map<String, dynamic> json) => TokenUsage(
        promptTokens: json['promptTokens'] as int? ?? 0,
        completionTokens: json['completionTokens'] as int? ?? 0,
        totalTokens: json['totalTokens'] as int? ?? 0,
      );
}

/// Aggregated usage + approximate cost for a completed job.
class UsageReport {
  const UsageReport({
    required this.jobId,
    required this.totalUsage,
    required this.chunkCount,
    this.approxCostUsd = 0.0,
  });

  final int jobId;
  final TokenUsage totalUsage;
  final int chunkCount;
  final double approxCostUsd;

  UsageReport copyWith({TokenUsage? totalUsage, double? approxCostUsd}) {
    return UsageReport(
      jobId: jobId,
      totalUsage: totalUsage ?? this.totalUsage,
      chunkCount: chunkCount,
      approxCostUsd: approxCostUsd ?? this.approxCostUsd,
    );
  }
}
