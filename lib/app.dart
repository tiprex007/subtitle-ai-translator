import 'package:flutter/material.dart';

import 'services/batch/batch_queue.dart';
import 'services/batch/transcription_service.dart';
import 'services/storage/job_store.dart';
import 'services/storage/settings_store.dart';
import 'ui/screens/home_screen.dart';

/// Root application widget.
class SubtitleAiApp extends StatelessWidget {
  const SubtitleAiApp({
    super.key,
    required this.settingsStore,
    required this.jobStore,
    required this.batchQueue,
    required this.transcriptionService,
  });

  final SettingsStore settingsStore;
  final JobStore jobStore;
  final BatchQueue batchQueue;
  final TranscriptionService transcriptionService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Subtitle AI Translator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6750A4),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6750A4),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: HomeScreen(
        settingsStore: settingsStore,
        jobStore: jobStore,
        batchQueue: batchQueue,
        transcriptionService: transcriptionService,
      ),
    );
  }
}
