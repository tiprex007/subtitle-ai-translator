// Local-only UI screenshot generator.
//
// Not part of the CI test suite (lives outside test/). It renders the real
// screens of the app at phone dimensions and writes golden PNGs into
// tool/goldens/ so a human can visually verify each section.
//
// Run with:
//   flutter test tool/screenshots_test.dart --update-goldens
//
// It loads the real Roboto font from the local Flutter SDK so text in the
// captures is readable instead of Ahem blocks.

// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:subtitle_ai_translator/app.dart';
import 'package:subtitle_ai_translator/models/app_settings.dart';
import 'package:subtitle_ai_translator/models/job.dart';
import 'package:subtitle_ai_translator/services/batch/batch_queue.dart';
import 'package:subtitle_ai_translator/services/batch/transcription_service.dart';
import 'package:subtitle_ai_translator/services/storage/job_store.dart';
import 'package:subtitle_ai_translator/services/storage/settings_store.dart';
import 'package:subtitle_ai_translator/ui/screens/preview_screen.dart';
import 'package:subtitle_ai_translator/ui/screens/queue_screen.dart';
import 'package:subtitle_ai_translator/ui/screens/settings_screen.dart';
import 'package:subtitle_ai_translator/ui/screens/transcribe_screen.dart';

const _sdkFonts = '/tmp/opencode/flutter/bin/cache/artifacts/material_fonts';

const _configured = AppSettings(
  baseUrl: 'https://openrouter.ai/api/v1',
  apiKey: 'sk-demo-1234',
  model: 'gpt-4o-mini',
  sourceLanguage: 'English',
  targetLanguage: 'Persian',
  maxTokensPerChunk: 1000,
  temperature: 0.3,
  promptRatePerMillion: 0.25,
  completionRatePerMillion: 1.0,
  sttModel: 'whisper-1',
);

/// Runner that never touches the network; used to satisfy service wiring.
class _NoopRunner implements JobRunner {
  @override
  Future<String> run(TranslationJob job, ValueChanged<JobProgress> onProgress) {
    throw StateError('not used in screenshot test');
  }
}

/// Runner that reports live progress but never finishes a job.
class _StallingRunner implements JobRunner {
  @override
  Future<String> run(TranslationJob job, ValueChanged<JobProgress> onProgress) {
    if (job.id == 1) {
      onProgress(
        JobProgress(
          jobId: job.id ?? 1,
          title: job.title,
          status: JobStatus.running,
          doneChunks: 4,
          totalChunks: 10,
          currentChunk: 4,
        ),
      );
    }
    return Completer<String>().future;
  }
}

/// Runner that completes every job instantly.
class _InstantRunner implements JobRunner {
  @override
  Future<String> run(TranslationJob job, ValueChanged<JobProgress> onProgress) {
    onProgress(
      JobProgress(
        jobId: job.id ?? 1,
        title: job.title,
        status: JobStatus.running,
        doneChunks: 1,
        totalChunks: 1,
        currentChunk: 1,
      ),
    );
    return Future.value('/tmp/out/${job.title}.translated.srt');
  }
}

class _Services {
  _Services({
    required this.settings,
    required this.jobs,
    required this.queue,
    required this.stt,
  });

  final SettingsStore settings;
  final JobStore jobs;
  final BatchQueue queue;
  final TranscriptionService stt;
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Roboto');
    for (final name in ['Regular', 'Medium', 'Bold']) {
      final bytes = File('$_sdkFonts/Roboto-$name.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  setUp(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('home screen — fresh install (no settings, no jobs)',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _phone(tester, height: 900);
    await tester.pumpWidget(_app(_services()));
    await _waitForAsyncWork(tester);
    await _capture(tester, 'home_unconfigured.png');
  });

  testWidgets('home screen — configured with saved jobs', (tester) async {
    SharedPreferences.setMockInitialValues({
      'app_settings_v1': jsonEncode(_configured.toJson()),
    });
    final services = _services();
    final now = DateTime.now();
    await tester.runAsync(() async {
      await services.jobs.insertJob(
        TranslationJob(
          title: 'Interstellar (English).srt',
          sourcePath: '/tmp/Interstellar (English).srt',
          format: 'srt',
          status: JobStatus.done,
          settingsJson: jsonEncode(_configured.toJson()),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await services.jobs.insertJob(
        TranslationJob(
          title: 'TED Talk 2026.mp3',
          sourcePath: '/tmp/TED Talk 2026.mp3',
          format: 'srt',
          status: JobStatus.running,
          settingsJson: jsonEncode(_configured.toJson()),
          createdAt: now.subtract(const Duration(hours: 1)),
          updatedAt: now,
        ),
      );
    });
    await _phone(tester, height: 950);
    await tester.pumpWidget(_app(services));
    await _waitForAsyncWork(tester);
    await _capture(tester, 'home_configured.png');
  });

  testWidgets('settings screen — filled form', (tester) async {
    SharedPreferences.setMockInitialValues({
      'app_settings_v1': jsonEncode(_configured.toJson()),
    });
    await _phone(tester, height: 1600);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: SettingsScreen(settingsStore: _services().settings),
      ),
    );
    await tester.pumpAndSettle();
    await _capture(tester, 'settings.png');
  });

  testWidgets('transcribe screen — configured API', (tester) async {
    SharedPreferences.setMockInitialValues({
      'app_settings_v1': jsonEncode(_configured.toJson()),
    });
    final services = _services();
    await _phone(tester, height: 700);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: TranscribeScreen(
          settingsStore: services.settings,
          jobStore: services.jobs,
          batchQueue: services.queue,
          transcriptionService: services.stt,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _capture(tester, 'transcribe.png');
  });

  testWidgets('preview screen — translated cues with editable fields',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'app_settings_v1': jsonEncode(_configured.toJson()),
    });
    const srtPath = '/tmp/interstellar_preview.srt';
    File(srtPath).writeAsStringSync('''
1
00:00:01,000 --> 00:00:03,500
We used to look up at the sky and wonder at our place in the stars.

2
00:00:03,600 --> 00:00:06,000
Now we just look down and worry about our place in the dirt.

3
00:00:06,100 --> 00:00:09,000
Love is the one thing we are capable of perceiving that transcends dimensions.
''');

    final services = _services();
    late int jobId;
    TranslationJob job;
    await tester.runAsync(() async {
      jobId = await services.jobs.insertJob(
        TranslationJob(
          title: 'Interstellar (English).srt',
          sourcePath: srtPath,
          format: 'srt',
          status: JobStatus.done,
          settingsJson: jsonEncode(_configured.toJson()),
        ),
      );
      await services.jobs.insertChunks(jobId, [
        ChunkRecord(
          jobId: jobId,
          index: 0,
          startCue: 1,
          endCue: 3,
          status: ChunkStatus.done,
          sourceText: File(srtPath).readAsStringSync(),
          translation: jsonEncode({
            '1': 'We used to look up at the sky and wonder at our place in the stars.',
            '2': 'Now we just look down and worry about our place in the dirt.',
            '3': 'Love is the one thing we can perceive that transcends dimensions.',
          }),
        ),
      ]);
    });

    final stored = await tester.runAsync(
      () => services.jobs.getJob(jobId),
    );
    job = stored!;
    await _phone(tester, height: 850);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: PreviewScreen(
          job: job,
          jobStore: services.jobs,
          settingsStore: services.settings,
          batchQueue: services.queue,
        ),
      ),
    );
    await _waitForAsyncWork(tester);
    await _capture(tester, 'preview_translations.png');
  });

  testWidgets('queue screen — live progress', (tester) async {
    final queue = BatchQueue(runner: _StallingRunner());
    await _phone(tester, height: 560);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: QueueScreen(
          batchQueue: queue,
          jobs: [
            _job(1, 'Interstellar (English).srt'),
            _job(2, 'TED Talk 2026.mp3'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _capture(tester, 'queue_progress.png');
  });

  testWidgets('queue result screen — batch finished', (tester) async {
    final queue = BatchQueue(runner: _InstantRunner());
    await _phone(tester, height: 560);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: QueueScreen(
          batchQueue: queue,
          jobs: [
            _job(1, 'Interstellar (English).srt'),
            _job(2, 'TED Talk 2026.mp3'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _capture(tester, 'queue_result.png');
  });
}

TranslationJob _job(int id, String title) => TranslationJob(
      id: id,
      title: title,
      sourcePath: '/tmp/$title',
      settingsJson: '{}',
    );

_Services _services() {
  final settingsStore = SettingsStore();
  final jobStore = JobStore(databasePath: inMemoryDatabasePath);
  return _Services(
    settings: settingsStore,
    jobs: jobStore,
    queue: BatchQueue(runner: _NoopRunner()),
    stt: TranscriptionService(
      settingsStore: settingsStore,
      jobStore: jobStore,
      createWhisperClient: (_) => throw StateError('not used'),
    ),
  );
}

Widget _app(_Services services) {
  return SubtitleAiApp(
    settingsStore: services.settings,
    jobStore: services.jobs,
    batchQueue: services.queue,
    transcriptionService: services.stt,
  );
}

ThemeData _theme() {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF6750A4),
      brightness: Brightness.light,
    ),
    useMaterial3: true,
  );
}

Future<void> _phone(WidgetTester tester, {required double height}) async {
  tester.view.devicePixelRatio = 3.0;
  tester.view.physicalSize = Size(1179, height * 3);
  addTearDown(tester.view.reset);
}

/// Lets the sqflite FFI isolate respond and then pumps the resulting frames.
Future<void> _waitForAsyncWork(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name'),
  );
}
