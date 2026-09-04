import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/job.dart';
import '../../services/batch/batch_queue.dart';
import '../../services/platform/subtitle_file_ops.dart';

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
        builder: (_) => QueueResultScreen(results: widget.batchQueue.progress),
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
  const QueueResultScreen({super.key, required this.results});

  final List<JobProgress> results;

  Future<void> _saveToLocation(BuildContext context, JobProgress result) async {
    final path = result.outputPath;
    if (path == null) return;
    try {
      final file = File(path);
      final content = await file.readAsString();
      final saved = await saveSubtitleToLocation(
        name: file.uri.pathSegments.last,
        content: content,
      );
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(SnackBar(
        content: Text(saved == null ? 'Save cancelled.' : 'Saved to $saved'),
      ));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  Future<void> _share(BuildContext context, JobProgress result) async {
    final path = result.outputPath;
    if (path == null) return;
    try {
      final file = File(path);
      final content = await file.readAsString();
      await shareSubtitleFile(
        name: file.uri.pathSegments.last,
        content: content,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not share: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = results.where((r) => r.status == JobStatus.done).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Batch finished')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.summarize),
              title: Text('$done of ${results.length} translated'),
            ),
          ),
          const SizedBox(height: 8),
          for (final result in results)
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    leading: Icon(
                      result.status == JobStatus.done
                          ? Icons.check_circle
                          : Icons.error,
                      color: result.status == JobStatus.done
                          ? Colors.green
                          : Colors.red,
                    ),
                    title: Text(result.title),
                    subtitle: Text(
                      result.status == JobStatus.done
                          ? 'Translated. Check the .translated.srt file next to the source.'
                          : result.error ?? 'Failed to translate.',
                    ),
                  ),
                  if (result.status == JobStatus.done &&
                      result.outputPath != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, bottom: 4),
                      child: Wrap(
                        children: [
                          TextButton.icon(
                            onPressed: () => _saveToLocation(context, result),
                            icon: const Icon(Icons.save_alt, size: 18),
                            label: const Text('Save to…'),
                          ),
                          if (supportsSystemShare)
                            TextButton.icon(
                              onPressed: () => _share(context, result),
                              icon: const Icon(Icons.share, size: 18),
                              label: const Text('Share'),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
