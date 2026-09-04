import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/app_settings.dart';
import '../../models/job.dart';
import '../../models/subtitle.dart';
import '../chunker/subtitle_chunker.dart';
import '../llm/openai_compatible_client.dart';
import '../pipeline/translation_pipeline.dart';
import '../storage/job_store.dart';
import '../storage/settings_store.dart';
import '../subtitle_parser/srt_parser.dart';
import 'batch_queue.dart';

/// A job runner that reads a subtitle file, translates it via the pipeline and
/// writes the translated file next to the source. Progress and chunk results
/// are persisted incrementally so a job can be resumed.
class SubtitleJobRunner implements JobRunner {
  SubtitleJobRunner({
    required this.jobStore,
    required this.settingsStore,
    required this.createClient,
  });

  final JobStore jobStore;
  final SettingsStore settingsStore;
  final OpenAiCompatibleClient Function(AppSettings settings) createClient;

  @override
  Future<String> run(TranslationJob job, ValueChanged<JobProgress> onProgress) async {
    if (job.id != null) {
      await jobStore.updateJobStatus(job.id!, JobStatus.running);
    }
    try {
      final outputPath = await _translate(job, onProgress);
      if (job.id != null) {
        await jobStore.updateJobStatus(job.id!, JobStatus.done);
      }
      return outputPath;
    } catch (_) {
      if (job.id != null) {
        try {
          await jobStore.updateJobStatus(job.id!, JobStatus.failed);
        } catch (_) {
          // Persisting the failure is best-effort.
        }
      }
      rethrow;
    }
  }

  Future<String> _translate(
    TranslationJob job,
    ValueChanged<JobProgress> onProgress,
  ) async {
    final settings = await settingsStore.loadSettings();
    if (!settings.isConfigured) {
      throw const LlmNotConfiguredException();
    }
    final glossary = await settingsStore.loadGlossary();

    final subtitle = _parseFile(job);
    final pipeline = TranslationPipeline(
      client: createClient(settings),
      chunker: const SubtitleChunker(),
    );

    // Load already-persisted translations for resume.
    final chunks = await jobStore.listChunks(job.id ?? -1);
    final existing = <int, String>{};
    for (final c in chunks) {
      if (c.translation == null || c.translation!.isEmpty) continue;
      final decoded = _decodeTranslations(c.translation!);
      existing.addAll(decoded);
    }

    final outcome = await pipeline.translate(
      subtitle: subtitle,
      settings: settings,
      glossary: glossary,
      existingTranslations: existing,
      onProgress: (done, total, current) {
        onProgress(JobProgress(
          jobId: job.id ?? -1,
          title: job.title,
          status: JobStatus.running,
          doneChunks: done,
          totalChunks: total,
          currentChunk: current,
        ));
      },
      onChunkComplete: (chunkIndex, translations, usage) async {
        await _persistChunk(job, chunkIndex, translations, usage);
      },
    );

    // Write output file.
    final outputPath = _outputPath(job.sourcePath);
    const writer = SrtWriter();
    final content = writer.build(outcome.subtitle, useTranslations: true);
    await File(outputPath).writeAsString(content);

    return outputPath;
  }

  Subtitle _parseFile(TranslationJob job) {
    final content = File(job.sourcePath).readAsStringSync();
    return const SrtParser().parse(content);
  }

  Future<void> _persistChunk(
    TranslationJob job,
    int chunkIndex,
    Map<int, String> translations,
    TokenUsage usage,
  ) async {
    if (job.id == null) return;
    final chunks = await jobStore.listChunks(job.id!);
    if (chunks.isEmpty) return;
    ChunkRecord? record;
    for (final c in chunks) {
      if (c.index == chunkIndex) {
        record = c;
        break;
      }
    }
    if (record == null) return;
    await jobStore.updateChunk(
      record.copyWith(
        status: ChunkStatus.done,
        translation: jsonEncode(
          translations.map((k, v) => MapEntry('$k', v)),
        ),
        usageJson: usageToJson(usage),
      ),
    );
  }

  /// Decodes a stored `{cueIndex: text}` JSON map into a typed map.
  Map<int, String> _decodeTranslations(String json) {
    final result = <int, String>{};
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return result;
      decoded.forEach((key, value) {
        final index = int.tryParse(key.toString());
        if (index != null && value is String && value.isNotEmpty) {
          result[index] = value;
        }
      });
    } catch (_) {
      // Stored data is corrupt; ignore and retranslate.
    }
    return result;
  }

  String _outputPath(String sourcePath) {
    final file = File(sourcePath);
    final dir = file.parent.path;
    final name = file.uri.pathSegments.last;
    final base = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
    return '$dir/$base.translated.srt';
  }
}

class LlmNotConfiguredException implements Exception {
  const LlmNotConfiguredException();

  @override
  String toString() => 'LLM is not configured. Add host URL, API key and model in Settings.';
}
