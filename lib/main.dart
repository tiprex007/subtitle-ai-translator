import 'package:flutter/material.dart';

import 'app.dart';
import 'services/batch/batch_queue.dart';
import 'services/batch/subtitle_job_runner.dart';
import 'services/batch/transcription_service.dart';
import 'services/llm/openai_compatible_client.dart';
import 'services/llm/rotating_key_client.dart';
import 'services/storage/job_store.dart';
import 'services/storage/settings_store.dart';
import 'services/stt/whisper_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsStore = SettingsStore();
  final jobStore = JobStore();
  final batchQueue = BatchQueue(
    runner: SubtitleJobRunner(
      jobStore: jobStore,
      settingsStore: settingsStore,
      createClient: (settings) {
        final keys = settings.allKeys;
        OpenAiCompatibleClient build(String key) => OpenAiCompatibleClient(
              baseUrl: settings.baseUrl,
              apiKey: key,
              timeout: Duration(seconds: settings.requestTimeoutSeconds),
              maxRetries: settings.maxRetries,
            );
        if (keys.length > 1) {
          return RotatingKeyClient(keys: keys, createClient: build);
        }
        return build(keys.isNotEmpty ? keys.first : '');
      },
    ),
  );
  final transcriptionService = TranscriptionService(
    settingsStore: settingsStore,
    jobStore: jobStore,
    createWhisperClient: (settings) => WhisperClient(
      baseUrl: settings.baseUrl,
      apiKey: settings.apiKey,
      timeout: const Duration(seconds: 300),
      maxRetries: settings.maxRetries,
    ),
  );

  runApp(
    SubtitleAiApp(
      settingsStore: settingsStore,
      jobStore: jobStore,
      batchQueue: batchQueue,
      transcriptionService: transcriptionService,
    ),
  );
}
