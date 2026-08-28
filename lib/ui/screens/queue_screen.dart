import 'package:flutter/material.dart';

import '../../models/job.dart';
import '../../services/batch/batch_queue.dart';

/// Live progress screen for the running batch queue.
class QueueScreen extends StatefulWidget {
  const QueueScreen({
    super.key,
    required this.batchQueue,
    required this.jobs,
  });

  final BatchQueue batchQueue;
  final List<TranslationJob> jobs;

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  @override
  void initState() {
    super.initState();
    widget.batchQueue.addListener(_onChange);
    _run();
  }

  @override
  void dispose() {
    widget.batchQueue.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _run() async {
    await widget.batchQueue.process(widget.jobs);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => QueueResultScreen(jobs: widget.jobs),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.batchQueue.progress;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Translating...'),
        actions: [
          IconButton(
            tooltip: 'Cancel',
            icon: const Icon(Icons.stop),
            onPressed: widget.batchQueue.isRunning
                ? widget.batchQueue.cancel
                : null,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final p in progress)
            _JobProgressTile(progress: p),
        ],
      ),
    );
  }
}

class _JobProgressTile extends StatelessWidget {
  const _JobProgressTile({required this.progress});

  final JobProgress progress;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _iconFor(progress.status),
                  color: _colorFor(progress.status),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    progress.title,
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  progress.status.name,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: progress.fraction),
            const SizedBox(height: 8),
            Text(
              'Chunk ${progress.currentChunk + 1} of ${progress.totalChunks} '
              '(${progress.doneChunks} translated)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (progress.error != null) ...[
              const SizedBox(height: 8),
              Text(
                progress.error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  IconData _iconFor(JobStatus status) {
    switch (status) {
      case JobStatus.done:
        return Icons.check_circle;
      case JobStatus.failed:
        return Icons.error;
      case JobStatus.running:
        return Icons.hourglass_top;
      case JobStatus.paused:
        return Icons.pause_circle;
      case JobStatus.pending:
        return Icons.schedule;
    }
  }

  Color _colorFor(JobStatus status) {
    switch (status) {
      case JobStatus.done:
        return Colors.green;
      case JobStatus.failed:
        return Colors.red;
      case JobStatus.running:
        return Colors.blue;
      case JobStatus.paused:
        return Colors.orange;
      case JobStatus.pending:
        return Colors.grey;
    }
  }
}

/// Screen shown after the batch finishes, summarizing each job.
class QueueResultScreen extends StatelessWidget {
  const QueueResultScreen({super.key, required this.jobs});

  final List<TranslationJob> jobs;

  @override
  Widget build(BuildContext context) {
    final done = jobs.where((j) => j.status == JobStatus.done).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Batch finished')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.summarize),
              title: Text('$done of ${jobs.length} translated'),
            ),
          ),
          const SizedBox(height: 8),
          for (final job in jobs)
            ListTile(
              leading: Icon(
                job.status == JobStatus.done ? Icons.check_circle : Icons.error,
                color: job.status == JobStatus.done ? Colors.green : Colors.red,
              ),
              title: Text(job.title),
              subtitle: Text(
                job.status == JobStatus.done
                    ? 'Translated. Check the .translated.srt file next to the source.'
                    : 'Failed to translate.',
              ),
            ),
        ],
      ),
    );
  }
}
