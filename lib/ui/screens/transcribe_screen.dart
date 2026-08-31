import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../models/app_settings.dart';
import '../../services/batch/batch_queue.dart';
import '../../services/batch/transcription_service.dart';
import '../../services/storage/job_store.dart';
import '../../services/storage/settings_store.dart';
import 'queue_screen.dart';

/// Step 1 of the video/audio -> subtitle flow: pick a media file and run
/// speech-to-text. Step 2 (translation) reuses the normal batch queue.
class TranscribeScreen extends StatefulWidget {
  const TranscribeScreen({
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
  State<TranscribeScreen> createState() => _TranscribeScreenState();
}

class _TranscribeScreenState extends State<TranscribeScreen> {
  AppSettings _settings = const AppSettings();
  bool _configured = false;
  String? _selectedPath;
  String? _selectedName;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final settings = await widget.settingsStore.loadSettings();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _configured = settings.isConfigured;
    });
  }

  Future<void> _pickFile() async {
    const typeGroup = XTypeGroup(
      label: 'Video / audio',
      extensions: [
        'mp4', 'mkv', 'mov', 'webm', 'avi', 'flv',
        'mp3', 'wav', 'm4a', 'ogg', 'flac', 'aac', 'mpga',
      ],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return;
    setState(() {
      _selectedPath = file.path;
      _selectedName = file.name;
      _error = null;
    });
  }

  Future<void> _start() async {
    final path = _selectedPath;
    if (path == null) return;
    if (!_configured) {
      setState(() => _error = 'Configure the API in Settings first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final job = await widget.transcriptionService.transcribeAndQueue(
        filePath: path,
        title: _selectedName ?? 'audio',
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => QueueScreen(
            batchQueue: widget.batchQueue,
            jobs: [job],
          ),
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Video / Audio → Subtitle')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Step 1 — Speech to text',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    _configured
                        ? 'Using ${_settings.sttModel} via ${_settings.baseUrl}. '
                            'Files up to 25 MB are supported.'
                        : 'API not configured. Open Settings to add host URL, '
                            'API key and model.',
                    style: Theme.of(context).textTheme.bodyMedium,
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
                  Text('Step 2 — Choose a video or audio file',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : _pickFile,
                        icon: const Icon(Icons.video_file),
                        label: const Text('Choose file'),
                      ),
                      FilledButton.icon(
                        onPressed: (_busy || _selectedPath == null)
                            ? null
                            : _start,
                        icon: const Icon(Icons.transcribe),
                        label: const Text('Transcribe & translate'),
                      ),
                    ],
                  ),
                  if (_selectedName != null) ...[
                    const SizedBox(height: 12),
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.movie),
                      title: Text(_selectedName!),
                      subtitle: Text(_selectedPath!),
                    ),
                  ],
                  if (_busy) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    Text(
                      'Transcribing and translating... this can take a while.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
