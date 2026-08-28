import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subtitle_ai_translator/models/job.dart';
import 'package:subtitle_ai_translator/services/batch/batch_queue.dart';

class _FakeRunner implements JobRunner {
  _FakeRunner({this.failOn = const {}});

  final Set<int> failOn;
  final List<ValueChanged<JobProgress>> callbacks = [];

  @override
  Future<String> run(
    TranslationJob job,
    ValueChanged<JobProgress> onProgress,
  ) async {
    callbacks.add(onProgress);
    if (failOn.contains(job.id)) {
      throw StateError('boom');
    }
    onProgress(JobProgress(
      jobId: job.id ?? -1,
      title: job.title,
      status: JobStatus.running,
      doneChunks: 2,
      totalChunks: 4,
      currentChunk: 1,
    ));
    await Future<void>.delayed(const Duration(milliseconds: 1));
    return '/out/${job.title}';
  }
}

TranslationJob _job(int id, String title) => TranslationJob(
      id: id,
      title: title,
      sourcePath: '/tmp/$title.srt',
      settingsJson: '{}',
    );

void main() {
  group('BatchQueue', () {
    test('runs jobs sequentially and marks them done', () async {
      final queue = BatchQueue(runner: _FakeRunner());
      final jobs = [_job(1, 'a'), _job(2, 'b')];

      final progressEvents = <List<JobProgress>>[];
      queue.addListener(() => progressEvents.add(queue.progress));

      await queue.process(jobs);

      expect(queue.isRunning, isFalse);
      expect(queue.progress.map((p) => p.status),
          everyElement(JobStatus.done));
      expect(queue.progress.map((p) => p.doneChunks), everyElement(2));
    });

    test('marks failed jobs without aborting the queue', () async {
      final queue = BatchQueue(runner: _FakeRunner(failOn: {1}));
      final jobs = [_job(1, 'a'), _job(2, 'b')];

      await queue.process(jobs);

      expect(queue.progress[0].status, JobStatus.failed);
      expect(queue.progress[0].error, contains('boom'));
      expect(queue.progress[1].status, JobStatus.done);
    });

    test('cancel stops after the current job', () async {
      final runner = _FakeRunner();
      final queue = BatchQueue(runner: runner);
      final jobs = [
        _job(1, 'a'),
        _job(2, 'b'),
        _job(3, 'c'),
      ];

      // Cancel on the first progress callback (i.e. during job 1).
      final first = runner.callbacks;
      queue.addListener(() {
        if (first.isNotEmpty) queue.cancel();
      });

      await queue.process(jobs);

      // At most one job should have been executed.
      expect(runner.callbacks.length, lessThanOrEqualTo(1));
    });

    test('process is a no-op while already running', () async {
      final runner = _FakeRunner();
      final queue = BatchQueue(runner: runner);

      final first = queue.process([_job(1, 'a')]);
      final second = queue.process([_job(2, 'b')]);
      await Future.wait([first, second]);

      // Only the first invocation ran a job.
      expect(runner.callbacks.length, 1);
    });
  });
}
