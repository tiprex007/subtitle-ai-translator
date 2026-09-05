import 'package:flutter/material.dart';

import '../../models/app_settings.dart';
import '../../models/glossary.dart';
import '../../services/storage/settings_store.dart';

/// Settings screen: API connection, translation defaults and glossary.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.settingsStore});

  final SettingsStore settingsStore;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _baseUrl;
  late final TextEditingController _apiKey;
  late final TextEditingController _model;
  late final TextEditingController _sourceLang;
  late final TextEditingController _targetLang;
  late final TextEditingController _maxTokens;
  late final TextEditingController _temperature;
  late final TextEditingController _promptRate;
  late final TextEditingController _completionRate;
  late final TextEditingController _sttModel;
  late final TextEditingController _sttLanguage;
  late final TextEditingController _glossaryText;

  AppSettings _settings = const AppSettings();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _baseUrl = TextEditingController();
    _apiKey = TextEditingController();
    _model = TextEditingController();
    _sourceLang = TextEditingController();
    _targetLang = TextEditingController();
    _maxTokens = TextEditingController();
    _temperature = TextEditingController();
    _promptRate = TextEditingController();
    _completionRate = TextEditingController();
    _sttModel = TextEditingController();
    _sttLanguage = TextEditingController();
    _glossaryText = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    _sourceLang.dispose();
    _targetLang.dispose();
    _maxTokens.dispose();
    _temperature.dispose();
    _promptRate.dispose();
    _completionRate.dispose();
    _sttModel.dispose();
    _sttLanguage.dispose();
    _glossaryText.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await widget.settingsStore.loadSettings();
    final glossary = await widget.settingsStore.loadGlossary();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _baseUrl.text = settings.baseUrl;
      _apiKey.text = settings.allKeys.join('\n');
      _model.text = settings.model;
      _sourceLang.text = settings.sourceLanguage;
      _targetLang.text = settings.targetLanguage;
      _maxTokens.text = settings.maxTokensPerChunk.toString();
      _temperature.text = settings.temperature.toString();
      _promptRate.text = settings.promptRatePerMillion.toString();
      _completionRate.text = settings.completionRatePerMillion.toString();
      _sttModel.text = settings.sttModel;
      _sttLanguage.text = settings.sttLanguage;
      _glossaryText.text = glossary.entries
          .map((e) => '${e.term} = ${e.translation}')
          .join('\n');
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final keys = _apiKey.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    final settings = _settings.copyWith(
      baseUrl: _baseUrl.text.trim(),
      apiKeys: keys,
      model: _model.text.trim(),
      sourceLanguage: _sourceLang.text.trim(),
      targetLanguage: _targetLang.text.trim(),
      maxTokensPerChunk: int.tryParse(_maxTokens.text.trim()) ?? 1000,
      temperature: double.tryParse(_temperature.text.trim()) ?? 0.3,
      promptRatePerMillion:
          double.tryParse(_promptRate.text.trim()) ?? 0.0,
      completionRatePerMillion:
          double.tryParse(_completionRate.text.trim()) ?? 0.0,
      sttModel: _sttModel.text.trim().isEmpty
          ? 'whisper-1'
          : _sttModel.text.trim(),
      sttLanguage: _sttLanguage.text.trim(),
    );
    await widget.settingsStore.saveSettings(settings);

    final glossary = Glossary(
      entries: _glossaryText.text
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .map((line) {
        final idx = line.indexOf('=');
        if (idx <= 0) {
          return GlossaryEntry(term: line, translation: '');
        }
        return GlossaryEntry(
          term: line.substring(0, idx).trim(),
          translation: line.substring(idx + 1).trim(),
        );
      }).toList(),
    );
    await widget.settingsStore.saveGlossary(glossary);

    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _sectionTitle('API connection'),
                TextField(
                  controller: _baseUrl,
                  decoration: const InputDecoration(
                    labelText: 'Base URL',
                    hintText: 'https://openrouter.ai/api/v1',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _apiKey,
                  obscureText: true,
                  maxLines: 4,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(
                    labelText: 'API keys (one per line)',
                    helperText:
                        'Add several keys for the same provider; they are '
                        'rotated automatically when one is rate-limited.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _model,
                  decoration: const InputDecoration(
                    labelText: 'Model',
                    hintText: 'gpt-4o-mini',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                _sectionTitle('Translation'),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _sourceLang,
                        decoration: const InputDecoration(
                          labelText: 'Source language',
                          hintText: 'English',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _targetLang,
                        decoration: const InputDecoration(
                          labelText: 'Target language',
                          hintText: 'Persian',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _maxTokens,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Max tokens per chunk',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _temperature,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Temperature',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _promptRate,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: r'Prompt $/1M tokens',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _completionRate,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: r'Completion $/1M tokens',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _sectionTitle('Speech-to-text (video/audio)'),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _sttModel,
                        decoration: const InputDecoration(
                          labelText: 'STT model',
                          hintText: 'whisper-1',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _sttLanguage,
                        decoration: const InputDecoration(
                          labelText: 'Language (ISO code)',
                          hintText: 'en, fa — empty = auto',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _sectionTitle('Glossary (name = translation)'),
                TextField(
                  controller: _glossaryText,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: 'John = جان\nHarry Potter = هری پاتر',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}
