import 'package:flutter/material.dart';

import 'app.dart';
import 'services/batch/batch_queue.dart';
import 'services/batch/subtitle_job_runner.dart';
import 'services/llm/openai_compatible_client.dart';
import 'services/storage/job_store.dart';
import 'services/storage/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsStore = SettingsStore();
  final jobStore = JobStore();
  final batchQueue = BatchQueue(
    runner: SubtitleJobRunner(
      jobStore: jobStore,
      settingsStore: settingsStore,
      createClient: (settings) => OpenAiCompatibleClient(
        baseUrl: settings.baseUrl,
        apiKey: settings.apiKey,
        timeout: Duration(seconds: settings.requestTimeoutSeconds),
        maxRetries: settings.maxRetries,
      ),
    ),
  );

  runApp(
    SubtitleAiApp(
      settingsStore: settingsStore,
      jobStore: jobStore,
      batchQueue: batchQueue,
    ),
  );
}
