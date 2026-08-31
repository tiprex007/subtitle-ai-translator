import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:subtitle_ai_translator/models/app_settings.dart';
import 'package:subtitle_ai_translator/models/job.dart';
import 'package:subtitle_ai_translator/models/stt.dart';
import 'package:subtitle_ai_translator/services/batch/transcription_service.dart';
import 'package:subtitle_ai_translator/services/storage/job_store.dart';
import 'package:subtitle_ai_translator/services/storage/settings_store.dart';
import 'package:subtitle_ai_translator/services/stt/whisper_client.dart';

class _FakeWhisper extends WhisperClient {
  _FakeWhisper({required super.baseUrl}) : super(apiKey: 'k');

  final List<SttSegment> segments = const [
    SttSegment(
      index: 0,
      start: Duration(seconds: 1),
      end: Duration(seconds: 3),
      text: 'Hello there.',
    ),
    SttSegment(
      index: 1,
      start: Duration(seconds: 3),
      end: Duration(seconds: 5),
      text: 'How are you?',
    ),
  ];

  @override
  Future<List<SttSegment>> transcribe({
    required String filePath,
    required String model,
    String? language,
  }) async {
    return segments;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late JobStore jobStore;
  late SettingsStore settingsStore;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('transcribe_test');
    jobStore = JobStore(databasePath: inMemoryDatabasePath);
    settingsStore = SettingsStore();
    SharedPreferences.setMockInitialValues({});
    await settingsStore.saveSettings(
      const AppSettings(
        baseUrl: 'https://example.com/v1',
        apiKey: 'secret',
        model: 'gpt-4o-mini',
        targetLanguage: 'Persian',
      ),
    );
  });

  tearDown(() async {
    await jobStore.close();
    tempDir.deleteSync(recursive: true);
  });

  test('writes a transcript SRT and queues a translation job with chunks',
      () async {
    final fake = _FakeWhisper(baseUrl: 'https://example.com/v1');
    final service = TranscriptionService(
      settingsStore: settingsStore,
      jobStore: jobStore,
      createWhisperClient: (_) => fake,
      documentsDir: () async => tempDir.path,
    );

    final source = File('${tempDir.path}/my movie.mp4');
    source.writeAsBytesSync([1, 2, 3]);

    final job = await service.transcribeAndQueue(
      filePath: source.path,
      title: 'my movie.mp4',
    );

    expect(job.id, isNotNull);
    expect(job.title, contains('my movie'));
    expect(job.sourcePath, '${tempDir.path}/my_movie.whisper.srt');

    final srt = File(job.sourcePath).readAsStringSync();
    expect(srt, contains('Hello there.'));
    expect(srt, contains('How are you?'));

    final chunks = await jobStore.listChunks(job.id!);
    expect(chunks, isNotEmpty);
    expect(chunks.map((c) => c.status),
        everyElement(ChunkStatus.pending));
  });

  test('throws when the API is not configured', () async {
    SharedPreferences.setMockInitialValues({});
    await settingsStore.saveSettings(const AppSettings());

    final service = TranscriptionService(
      settingsStore: settingsStore,
      jobStore: jobStore,
      createWhisperClient: (_) => _FakeWhisper(baseUrl: 'x'),
      documentsDir: () async => tempDir.path,
    );

    expect(
      () => service.transcribeAndQueue(
        filePath: '${tempDir.path}/a.mp3',
        title: 'a.mp3',
      ),
      throwsA(isA<TranscriptionNotConfiguredException>()),
    );
  });
}
