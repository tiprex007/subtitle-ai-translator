import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../models/app_settings.dart';
import '../../models/job.dart';
import '../../services/batch/batch_queue.dart';
import '../../services/batch/job_skeleton.dart';
import '../../services/batch/transcription_service.dart';
import '../../services/storage/job_store.dart';
import '../../services/storage/settings_store.dart';
import 'preview_screen.dart';
import 'queue_screen.dart';
import 'settings_screen.dart';
import 'transcribe_screen.dart';

/// Main screen: pick files, start translation, manage saved jobs.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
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
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<String> _selectedFiles = [];
  AppSettings _settings = const AppSettings();
  bool _settingsLoaded = false;
  List<TranslationJob> _jobs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await widget.settingsStore.loadSettings();
    final jobs = await widget.jobStore.listJobs();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _settingsLoaded = true;
      _jobs = jobs;
    });
  }

  Future<void> _pickFiles() async {
    const typeGroup = XTypeGroup(
      label: 'Subtitle files',
      extensions: ['srt', 'ass', 'ssa', 'vtt'],
    );
    final files = await openFiles(acceptedTypeGroups: [typeGroup]);
    if (files.isEmpty) return;
    setState(() {
      _selectedFiles.addAll(files.map((f) => f.path));
    });
  }

  Future<void> _startTranslation() async {
    if (_selectedFiles.isEmpty) return;
    if (!_settings.isConfigured) {
      _showSnack('Configure the API in Settings first.');
      return;
    }

    final jobs = <TranslationJob>[];
    for (final path in _selectedFiles) {
      final job = TranslationJob(
        title: path.split(Platform.pathSeparator).last,
        sourcePath: path,
        format: _formatOf(path),
        settingsJson: jsonEncode(_settings.toJson()),
      );
      final id = await widget.jobStore.insertJob(job);
      jobs.add(job.copyWith(id: id));
    }

    // Persist the empty chunk skeleton so resume knows the chunk count.
    for (final job in jobs) {
      await persistChunkSkeleton(
        jobStore: widget.jobStore,
        job: job,
        settings: _settings,
      );
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QueueScreen(
          batchQueue: widget.batchQueue,
          jobs: jobs,
        ),
      ),
    );

    if (mounted) {
      setState(() {
        _selectedFiles.clear();
      });
      await _load();
    }
  }

  Future<void> _openTranscribe() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TranscribeScreen(
          settingsStore: widget.settingsStore,
          jobStore: widget.jobStore,
          batchQueue: widget.batchQueue,
          transcriptionService: widget.transcriptionService,
        ),
      ),
    );
    await _load();
  }

  String _formatOf(String path) {
    final ext = path.split('.').last.toLowerCase();
    return ext;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Subtitle AI Translator'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(settingsStore: widget.settingsStore),
                ),
              );
              await _load();
            },
          ),
        ],
      ),
      body: _settingsLoaded
          ? _buildBody()
          : const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildBody() {
    final notConfigured = !_settings.isConfigured;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Step 1 — API setup',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      notConfigured ? Icons.error_outline : Icons.check_circle,
                      color: notConfigured ? Colors.orange : Colors.green,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        notConfigured
                            ? 'Host URL, API key and model not configured yet.'
                            : 'Using ${_settings.model} '
                                '(${_settings.baseUrl})',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Step 2 — Select subtitle files',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _pickFiles,
                      icon: const Icon(Icons.file_open),
                      label: const Text('Add files'),
                    ),
                    FilledButton.icon(
                      onPressed: _selectedFiles.isEmpty ? null : _startTranslation,
                      icon: const Icon(Icons.translate),
                      label: const Text('Translate'),
                    ),
                  ],
                ),
                if (_selectedFiles.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final f in _selectedFiles)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.movie),
                      title: Text(f.split(Platform.pathSeparator).last),
                      subtitle: Text(f),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Step 3 — Video/audio to subtitles',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _openTranscribe,
                  icon: const Icon(Icons.video_file),
                  label: const Text('Transcribe video/audio'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Speech-to-text (e.g. Whisper) then translate to '
                  '${_settings.targetLanguage}.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Jobs', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (_jobs.isEmpty)
                  Text('No jobs yet.',
                      style: Theme.of(context).textTheme.bodyMedium),
                for (final job in _jobs)
                  ListTile(
                    dense: true,
                    leading: Icon(_iconForStatus(job.status)),
                    title: Text(job.title),
                    subtitle: Text(
                      '${job.status.name} — ${_formatDate(job.updatedAt)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Preview / resume',
                          icon: const Icon(Icons.visibility),
                          onPressed: () => _openJob(job),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await widget.jobStore.deleteJob(job.id!);
                            await _load();
                          },
                        ),
                      ],
                    ),
                    onTap: () => _openJob(job),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openJob(TranslationJob job) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PreviewScreen(
          job: job,
          jobStore: widget.jobStore,
          settingsStore: widget.settingsStore,
          batchQueue: widget.batchQueue,
        ),
      ),
    );
    await _load();
  }

  IconData _iconForStatus(JobStatus status) {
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

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }
}
