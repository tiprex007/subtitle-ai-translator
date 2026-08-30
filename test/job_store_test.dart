import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:subtitle_ai_translator/models/job.dart';
import 'package:subtitle_ai_translator/services/storage/job_store.dart';

void main() {
  group('JobStore', () {
    late JobStore store;

    setUp(() async {
      store = JobStore(databasePath: inMemoryDatabasePath);
      // Trigger DB creation eagerly so schema errors surface in setUp.
      await store.insertJob(
        const TranslationJob(
          title: 'warmup',
          sourcePath: '/tmp/warmup.srt',
          settingsJson: '{}',
        ),
      );
    });

    tearDown(() => store.close());

    test('creates schema and inserts a job', () async {
      final id = await store.insertJob(
        const TranslationJob(
          title: 'movie.srt',
          sourcePath: '/tmp/movie.srt',
          settingsJson: '{}',
        ),
      );
      expect(id, greaterThan(0));

      final jobs = await store.listJobs();
      expect(jobs.map((j) => j.title), contains('movie.srt'));
    });

    test('persists chunk records and updates them in order', () async {
      final jobId = await store.insertJob(
        const TranslationJob(
          title: 'movie.srt',
          sourcePath: '/tmp/movie.srt',
          settingsJson: '{}',
        ),
      );
      await store.insertChunks(jobId, [
        ChunkRecord(
          jobId: jobId,
          index: 0,
          startCue: 1,
          endCue: 4,
          sourceText: '1: a\n2: b',
        ),
        ChunkRecord(
          jobId: jobId,
          index: 1,
          startCue: 5,
          endCue: 8,
          sourceText: '5: c\n6: d',
        ),
      ]);

      var chunks = await store.listChunks(jobId);
      expect(chunks, hasLength(2));
      expect(chunks.map((c) => c.index), [0, 1]);
      expect(chunks.every((c) => c.status == ChunkStatus.pending), isTrue);

      await store.updateChunk(
        chunks[1].copyWith(
          status: ChunkStatus.done,
          translation: '{"5":"c","6":"d"}',
        ),
      );

      chunks = await store.listChunks(jobId);
      expect(chunks[0].status, ChunkStatus.pending);
      expect(chunks[1].status, ChunkStatus.done);
      expect(chunks[1].translation, contains('c'));
    });

    test('deleting a job removes its chunks', () async {
      final jobId = await store.insertJob(
        const TranslationJob(
          title: 'movie.srt',
          sourcePath: '/tmp/movie.srt',
          settingsJson: '{}',
        ),
      );
      await store.insertChunks(jobId, [
        ChunkRecord(jobId: jobId, index: 0, startCue: 1, endCue: 4),
      ]);

      await store.deleteJob(jobId);

      expect(await store.listChunks(jobId), isEmpty);
      expect(await store.getJob(jobId), isNull);
    });
  });
}
