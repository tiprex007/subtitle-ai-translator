import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/job.dart';
import '../../models/subtitle.dart';
import '../../services/batch/batch_queue.dart';
import '../../services/platform/subtitle_file_ops.dart';
import '../../services/storage/job_store.dart';
import '../../services/storage/settings_store.dart';
import '../../services/subtitle_parser/srt_parser.dart';
import 'queue_screen.dart';

/// Preview and manual editing of a job's translations, with resume support.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.job,
    required this.jobStore,
    required this.settingsStore,
    required this.batchQueue,
  });

  final TranslationJob job;
  final JobStore jobStore;
  final SettingsStore settingsStore;
  final BatchQueue batchQueue;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final List<TextEditingController> _controllers;
  late Subtitle _subtitle;
  bool _loaded = false;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _controllers = [];
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final content = File(widget.job.sourcePath).readAsStringSync();
      final subtitle = const SrtParser().parse(content);

      // Merge persisted translations.
      final chunks = await widget.jobStore.listChunks(widget.job.id ?? -1);
      final translations = <int, String>{};
      for (final chunk in chunks) {
        if (chunk.translation == null || chunk.translation!.isEmpty) continue;
        final decoded = jsonDecode(chunk.translation!) as Map;
        decoded.forEach((key, value) {
          final index = int.tryParse(key.toString());
          if (index != null && value is String) {
            translations[index] = value;
          }
        });
      }
      final merged = Subtitle(
        cues: [
          for (final cue in subtitle.cues)
            cue.copyWith(
              translation: translations[cue.index] ?? cue.translation,
            ),
        ],
      );

      if (!mounted) return;
      setState(() {
        _subtitle = merged;
        _loaded = true;
        _controllers
          ..clear()
          ..addAll(
            merged.cues.map(
              (c) => TextEditingController(text: c.translation ?? ''),
            ),
          );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
    }
  }

  Future<void> _saveToLocation() async {
    final content = _buildOutput();
    final name = _suggestedName();
    if (mounted) setState(() => _busy = true);
    try {
      final saved = await saveSubtitleToLocation(
        name: name,
        content: content,
      );
      if (!mounted) return;
      if (saved == null) {
        _showSnack('Save cancelled.');
      } else {
        _showSnack('Saved to $saved');
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    final content = _buildOutput();
    if (!mounted) return;
    try {
      await shareSubtitleFile(name: _suggestedName(), content: content);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Could not share: $e');
    }
  }

  String _suggestedName() {
    final name = widget.job.title;
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    return '$base.translated.srt';
  }

  /// Serialises the current on-screen translations to an SRT document.
  String _buildOutput() {
    final cues = <SubtitleCue>[];
    for (var i = 0; i < _subtitle.cues.length; i++) {
      final cue = _subtitle.cues[i];
      final text = _controllers[i].text.trim();
      cues.add(cue.copyWith(
        translation: text.isEmpty ? null : text,
      ));
    }
    return const SrtWriter()
        .build(Subtitle(cues: cues), useTranslations: true);
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _resume() async {
    final navigator = Navigator.of(context);
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => QueueScreen(
          batchQueue: widget.batchQueue,
          jobs: [widget.job],
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.job.title),
        actions: [
          if (supportsSystemShare)
            IconButton(
              tooltip: 'Share subtitle',
              icon: const Icon(Icons.share),
              onPressed: (_loaded && !_busy) ? _share : null,
            ),
          IconButton(
            tooltip: 'Save subtitle as…',
            icon: const Icon(Icons.save_alt),
            onPressed: (_loaded && !_busy) ? _saveToLocation : null,
          ),
          IconButton(
            tooltip: 'Resume translation',
            icon: const Icon(Icons.play_arrow),
            onPressed: _resume,
          ),
        ],
      ),
      body: _error.isNotEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Could not preview this file:\n$_error',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : !_loaded
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _subtitle.cues.length,
                  itemBuilder: (context, i) {
                    final cue = _subtitle.cues[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${cue.index} — '
                              '${formatDuration(cue.start)} → '
                              '${formatDuration(cue.end)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              cue.text,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _controllers[i],
                              maxLines: 2,
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Translation',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
