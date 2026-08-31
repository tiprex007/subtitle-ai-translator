import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/app_settings.dart';
import '../../models/job.dart';
import '../../models/subtitle.dart';
import '../stt/segments_to_subtitle.dart';
import '../stt/whisper_client.dart';
import '../storage/job_store.dart';
import '../storage/settings_store.dart';
import '../subtitle_parser/srt_parser.dart';
import 'job_skeleton.dart';

/// Orchestrates the "video/audio -> subtitles" flow:
/// speech-to-text, persist the transcript as an SRT file, then enqueue a
/// regular translation job so the existing pipeline (resume, glossary,
/// cost estimate, preview) handles the rest unchanged.
class TranscriptionService {
  TranscriptionService({
    required this.settingsStore,
    required this.jobStore,
    required this.createWhisperClient,
    Future<String> Function()? documentsDir,
  }) : _documentsDir = documentsDir ?? _defaultDocumentsDir;

  final SettingsStore settingsStore;
  final JobStore jobStore;
  final WhisperClient Function(AppSettings settings) createWhisperClient;
  final Future<String> Function() _documentsDir;

  /// Transcribes [filePath], writes the transcript SRT into the app documents
  /// directory and returns a ready-to-run translation job.
  Future<TranslationJob> transcribeAndQueue({
    required String filePath,
    required String title,
  }) async {
    final settings = await settingsStore.loadSettings();
    if (!settings.isConfigured) {
      throw const TranscriptionNotConfiguredException();
    }

    final client = createWhisperClient(settings);
    final segments = await client.transcribe(
      filePath: filePath,
      model: settings.sttModel,
      language: settings.sttLanguage,
    );

    final transcript = segmentsToSubtitle(segments);
    final srtPath = await _writeTranscript(filePath, transcript);

    final job = TranslationJob(
      title: '$title (transcribed)',
      sourcePath: srtPath,
      format: 'srt',
      settingsJson: jsonEncode(settings.toJson()),
    );
    final id = await jobStore.insertJob(job);
    final saved = job.copyWith(id: id);
    await persistChunkSkeleton(
      jobStore: jobStore,
      job: saved,
      settings: settings,
    );
    return saved;
  }

  Future<String> _writeTranscript(String sourcePath, Subtitle subtitle) async {
    final dir = await _documentsDir();
    final base = p.basenameWithoutExtension(sourcePath);
    final safeBase = base.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    final path = p.join(dir, '$safeBase.whisper.srt');
    await File(path)
        .writeAsString(const SrtWriter().build(subtitle, useTranslations: true));
    return path;
  }

  static Future<String> _defaultDocumentsDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }
}

class TranscriptionNotConfiguredException implements Exception {
  const TranscriptionNotConfiguredException();

  @override
  String toString() =>
      'API is not configured. Add host URL, API key and model in Settings.';
}
