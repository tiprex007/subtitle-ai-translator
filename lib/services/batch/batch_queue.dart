import 'package:flutter/foundation.dart';

import '../../models/job.dart';

/// Mutable progress state for a running job.
@immutable
class JobProgress {
  const JobProgress({
    required this.jobId,
    required this.title,
    required this.status,
    this.doneChunks = 0,
    this.totalChunks = 0,
    this.currentChunk = 0,
    this.error,
    this.outputPath,
  });

  final int jobId;
  final String title;
  final JobStatus status;
  final int doneChunks;
  final int totalChunks;
  final int currentChunk;
  final String? error;

  /// Absolute path of the translated file, set once a job finishes.
  final String? outputPath;

  double get fraction {
    if (totalChunks == 0) return 0;
    return (doneChunks / totalChunks).clamp(0.0, 1.0);
  }

  JobProgress copyWith({
    JobStatus? status,
    int? doneChunks,
    int? totalChunks,
    int? currentChunk,
    String? error,
    String? outputPath,
  }) {
    return JobProgress(
      jobId: jobId,
      title: title,
      status: status ?? this.status,
      doneChunks: doneChunks ?? this.doneChunks,
      totalChunks: totalChunks ?? this.totalChunks,
      currentChunk: currentChunk ?? this.currentChunk,
      error: error ?? this.error,
      outputPath: outputPath ?? this.outputPath,
    );
  }
}

/// Callback interface the batch queue uses to run a single job.
abstract class JobRunner {
  /// Runs [job]. Progress is reported through [onProgress]. Returns the path
  /// where the translated file was written, or throws on failure.
  Future<String> run(TranslationJob job, ValueChanged<JobProgress> onProgress);
}

/// Serial queue that runs translation jobs one at a time and notifies
/// listeners of progress.
class BatchQueue extends ChangeNotifier {
  BatchQueue({required this.runner});

  final JobRunner runner;
  final List<JobProgress> _progress = [];
  bool _running = false;
  bool _cancelled = false;

  List<JobProgress> get progress => List.unmodifiable(_progress);

  bool get isRunning => _running;

  /// Enqueues [jobs] and processes them sequentially.
  ///
  /// Completes when all jobs finish (successfully or with errors), unless
  /// [cancel] is called. Individual failures do not abort the queue.
  Future<void> process(List<TranslationJob> jobs) async {
    if (_running) return;
    _running = true;
    _cancelled = false;
    _progress
      ..clear()
      ..addAll(jobs.map(_initialProgress));

    for (var i = 0; i < jobs.length; i++) {
      if (_cancelled) break;
      final job = jobs[i];
      final p = _progress[i];
      _progress[i] = p.copyWith(status: JobStatus.running);
      notifyListeners();
      try {
        final outputPath = await runner.run(job, (update) {
          _progress[i] = update.copyWith(status: JobStatus.running);
          notifyListeners();
        });
        _progress[i] = _progress[i]
            .copyWith(status: JobStatus.done, outputPath: outputPath);
      } catch (e) {
        _progress[i] = _progress[i]
            .copyWith(status: JobStatus.failed, error: e.toString());
      }
      notifyListeners();
    }
    _running = false;
    notifyListeners();
  }

  JobProgress _initialProgress(TranslationJob job) {
    return JobProgress(
      jobId: job.id ?? -1,
      title: job.title,
      status: JobStatus.pending,
    );
  }

  /// Requests cancellation after the current job/chunk finishes.
  void cancel() {
    _cancelled = true;
  }
}
