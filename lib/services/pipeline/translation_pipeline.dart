import '../../models/app_settings.dart';
import '../../models/glossary.dart';
import '../../models/job.dart';
import '../../models/subtitle.dart';
import '../chunker/subtitle_chunker.dart';
import '../llm/llm_client.dart';
import 'prompts.dart';

/// Result of translating one chunk.
class ChunkOutcome {
  const ChunkOutcome({
    required this.index,
    required this.translations,
    required this.memoryNote,
    required this.usage,
  });

  final int index;

  /// Map from cue index (1-based) to translated text.
  final Map<int, String> translations;
  final String memoryNote;
  final TokenUsage usage;
}

/// Result of translating a whole file.
class JobOutcome {
  const JobOutcome({
    required this.subtitle,
    required this.report,
    required this.failedChunks,
  });

  final Subtitle subtitle;
  final UsageReport report;
  final List<int> failedChunks;

  bool get hasFailures => failedChunks.isNotEmpty;
}

/// Progress callback: [doneChunks], [totalChunks], current [chunkIndex].
typedef PipelineProgress = void Function(int doneChunks, int totalChunks, int chunkIndex);

/// Per-chunk completion callback used to persist results incrementally.
typedef ChunkCompleteCallback = Future<void> Function(
  int chunkIndex,
  Map<int, String> translations,
  TokenUsage usage,
);

/// Translates a subtitle file chunk by chunk, chaining memory forward.
class TranslationPipeline {
  TranslationPipeline({
    required this.client,
    required this.chunker,
    this.promptBuilder = const PromptBuilder(),
    this.memoryMaxChars = 2000,
  });

  final LlmClient client;
  final SubtitleChunker chunker;
  final PromptBuilder promptBuilder;

  /// Upper bound for the accumulated memory note so small-context models
  /// are not overloaded.
  final int memoryMaxChars;

  /// Translates [subtitle] using [settings] and [glossary].
  ///
  /// When [existingTranslations] is provided (from a previous run), chunks
  /// whose cues already have translations are skipped. The returned subtitle
  /// carries all translations.
  Future<JobOutcome> translate({
    required Subtitle subtitle,
    required AppSettings settings,
    required Glossary glossary,
    Map<int, String> existingTranslations = const {},
    PipelineProgress? onProgress,
    ChunkCompleteCallback? onChunkComplete,
  }) async {
    final chunks = chunker.chunk(
      subtitle.cues,
      budgetTokens: settings.maxTokensPerChunk,
    );

    var memory = '';
    final translations = <int, String>{...existingTranslations};
    var usageAccum = TokenUsage.zero();
    final failedChunks = <int>[];
    var chunksDone = 0;

    for (var ci = 0; ci < chunks.length; ci++) {
      final chunk = chunks[ci];
      onProgress?.call(chunksDone, chunks.length, ci);

      // Skip chunks fully translated already.
      final missing = chunk.where((c) => translations[c.index] == null).toList();
      if (missing.isEmpty) {
        chunksDone++;
        continue;
      }

      final chunkTranslations = <int, String>{};
      final chunkOutcome = await _translateChunk(
        chunk: missing,
        settings: settings,
        glossary: glossary,
        memory: memory,
      );
      usageAccum += chunkOutcome.usage;
      for (final entry in chunkOutcome.translations.entries) {
        translations[entry.key] = entry.value;
        chunkTranslations[entry.key] = entry.value;
      }
      if (chunkOutcome.translations.length != missing.length) {
        failedChunks.add(ci);
      }

      // Update memory from this chunk's content.
      if (chunkOutcome.translations.isNotEmpty) {
        final sourceText = missing
            .map((c) => '${c.index}: ${c.text}')
            .join('\n');
        final translatedText = missing
            .map((c) => chunkTranslations[c.index] ?? '')
            .join('\n');
        final note = await _deriveMemory(
          sourceText: sourceText,
          translatedText: translatedText,
          glossary: glossary,
          settings: settings,
        );
        memory = _mergeMemory(memory, note);
      }

      await onChunkComplete?.call(ci, chunkTranslations, chunkOutcome.usage);

      chunksDone++;
    }
    onProgress?.call(chunksDone, chunks.length, chunks.length);

    final translatedSubtitle = Subtitle(
      cues: [
        for (final cue in subtitle.cues)
          cue.copyWith(
            translation: translations[cue.index],
          ),
      ],
    );

    final report = UsageReport(
      jobId: 0,
      totalUsage: usageAccum,
      chunkCount: chunks.length,
      approxCostUsd: _estimateCost(
        usageAccum,
        settings.promptRatePerMillion,
        settings.completionRatePerMillion,
      ),
    );

    return JobOutcome(
      subtitle: translatedSubtitle,
      report: report,
      failedChunks: failedChunks,
    );
  }

  Future<ChunkOutcome> _translateChunk({
    required List<SubtitleCue> chunk,
    required AppSettings settings,
    required Glossary glossary,
    required String memory,
  }) async {
    final texts = chunk.map((c) => c.text).toList();
    final numbered = promptBuilder.numberLines(texts);

    final systemPrompt = promptBuilder.systemPrompt(
      targetLanguage: settings.targetLanguage,
      sourceLanguage: settings.sourceLanguage,
      glossary: glossary,
      memory: memory,
    );

    var response = await client.chat(
      model: settings.model,
      messages: [
        ChatMessage(role: 'system', content: systemPrompt),
        ChatMessage(
          role: 'user',
          content: promptBuilder.chunkPrompt(numberedLines: numbered),
        ),
      ],
      temperature: settings.temperature,
      maxTokens: settings.maxTokensPerChunk,
    );

    final parsed = _parseNumberedResponse(response.content);

    // Fallback: if numbering is lost, map positionally.
    final translations = <int, String>{};
    for (var i = 0; i < chunk.length; i++) {
      final cue = chunk[i];
      final byNumber = parsed[cue.index];
      if (byNumber != null) {
        translations[cue.index] = byNumber;
      } else if (i < response.content.trim().split('\n').length) {
        final line = response.content.trim().split('\n')[i];
        final cleaned = _stripLineNumberPrefix(line);
        if (cleaned.isNotEmpty) {
          translations[cue.index] = cleaned;
        }
      }
    }

    final usage = response.hasUsage
        ? TokenUsage(
            promptTokens: response.promptTokens!,
            completionTokens: response.completionTokens!,
            totalTokens:
                (response.promptTokens ?? 0) + (response.completionTokens ?? 0),
          )
        : _estimateUsage(systemPrompt, response.content);

    return ChunkOutcome(
      index: 0,
      translations: translations,
      memoryNote: '',
      usage: usage,
    );
  }

  /// Asks the model for a memory note; falls back to the raw text when the
  /// memory derivation call fails (never lets memory break translation).
  Future<String> _deriveMemory({
    required String sourceText,
    required String translatedText,
    required Glossary glossary,
    required AppSettings settings,
  }) async {
    try {
      final response = await client.chat(
        model: settings.model,
        messages: [
          const ChatMessage(
            role: 'system',
            content: 'You extract concise translation memory notes.',
          ),
          ChatMessage(
            role: 'user',
            content: promptBuilder.memoryPrompt(
              sourceText: sourceText,
              translatedText: translatedText,
              glossaryBlock: glossary.toPromptBlock(),
            ),
          ),
        ],
        temperature: 0,
        maxTokens: 256,
      );
      return response.content.trim();
    } catch (_) {
      return '';
    }
  }

  String _mergeMemory(String existing, String note) {
    final merged = '$existing\n$note'.trim();
    if (merged.length <= memoryMaxChars) return merged;
    // Keep the most recent note (and as much of the older as fits).
    if (note.length >= memoryMaxChars) {
      return note.substring(0, memoryMaxChars);
    }
    final keep = memoryMaxChars - note.length;
    final oldTail = existing.length <= keep
        ? existing
        : existing.substring(existing.length - keep);
    return '$oldTail\n$note'.trim();
  }

  /// Parses `N: text` style lines into a map of index -> text.
  Map<int, String> _parseNumberedResponse(String content) {
    final result = <int, String>{};
    final lines = content.split('\n');
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final m = RegExp(r'^(\d+)\s*[:.)]\s*(.*)$').firstMatch(line);
      if (m == null) continue;
      final index = int.parse(m.group(1)!);
      final text = m.group(2)!.trim();
      if (text.isNotEmpty) {
        result[index] = text;
      }
    }
    return result;
  }

  String _stripLineNumberPrefix(String line) {
    final m = RegExp(r'^\s*(\d+)\s*[:.)]\s*(.*)$').firstMatch(line);
    if (m == null) return line.trim();
    return m.group(2)!.trim();
  }

  TokenUsage _estimateUsage(String systemPrompt, String response) {
    return TokenUsage(
      promptTokens: defaultTokenEstimator(systemPrompt),
      completionTokens: defaultTokenEstimator(response),
      totalTokens: defaultTokenEstimator(systemPrompt) +
          defaultTokenEstimator(response),
    );
  }

  double _estimateCost(
    TokenUsage usage,
    double promptRate,
    double completionRate,
  ) {
    if (promptRate <= 0 && completionRate <= 0) return 0;
    return (usage.promptTokens / 1000000) * promptRate +
        (usage.completionTokens / 1000000) * completionRate;
  }
}
