import 'package:flutter_test/flutter_test.dart';
import 'package:subtitle_ai_translator/models/app_settings.dart';
import 'package:subtitle_ai_translator/models/glossary.dart';
import 'package:subtitle_ai_translator/models/subtitle.dart';
import 'package:subtitle_ai_translator/services/chunker/subtitle_chunker.dart';
import 'package:subtitle_ai_translator/services/llm/llm_client.dart';
import 'package:subtitle_ai_translator/services/pipeline/translation_pipeline.dart';

/// A fake LLM client that translates every word to "<TRANS>" and answers the
/// memory prompt with a fixed note.
class FakeLlmClient implements LlmClient {
  FakeLlmClient({this.failChunks = 0});

  int failChunks;
  final List<List<ChatMessage>> calls = [];
  bool disposed = false;

  @override
  Future<List<LlmModel>> listModels() async => const [];

  @override
  Future<ChatResponse> chat({
    required String model,
    required List<ChatMessage> messages,
    double temperature = 0.3,
    int? maxTokens,
  }) async {
    calls.add(messages);
    final userContent = messages.last.content;
    if (userContent.contains('memory note')) {
      return const ChatResponse(
        content: 'Memory: keep names unchanged, informal tone.',
        promptTokens: 10,
        completionTokens: 10,
      );
    }
    // Parse numbered lines like "1: hello" and translate each.
    final lines = userContent.split('\n').where((l) => l.trim().isNotEmpty);
    final buffer = StringBuffer();
    for (final line in lines) {
      final m = RegExp(r'^(\d+)\s*:\s*(.*)$').firstMatch(line);
      if (m == null) continue;
      final index = m.group(1)!;
      final text = m.group(2)!;
      if (failChunks > 0) {
        failChunks--;
        buffer.writeln('$index: '); // empty translation -> failure
      } else {
        buffer.writeln('$index: <TRANS> $text');
      }
    }
    return ChatResponse(
      content: buffer.toString().trim(),
      promptTokens: 5,
      completionTokens: 5,
    );
  }

  @override
  void dispose() {
    disposed = true;
  }
}

SubtitleCue _cue(int index, String text) => SubtitleCue(
      index: index,
      start: Duration(seconds: index),
      end: Duration(seconds: index + 1),
      text: text,
    );

void main() {
  const settings = AppSettings(
    model: 'test-model',
    targetLanguage: 'fa',
    maxTokensPerChunk: 200,
  );

  group('TranslationPipeline', () {
    test('translates all cues and preserves index/order', () async {
      final client = FakeLlmClient();
      final pipeline = TranslationPipeline(
        client: client,
        chunker: const SubtitleChunker(),
      );
      final subtitle = Subtitle(
        cues: List.generate(10, (i) => _cue(i + 1, 'word $i')),
      );
      final outcome = await pipeline.translate(
        subtitle: subtitle,
        settings: settings,
        glossary: const Glossary(),
      );
      expect(outcome.hasFailures, isFalse);
      expect(outcome.subtitle.cues, hasLength(10));
      for (var i = 0; i < 10; i++) {
        final cue = outcome.subtitle.cues[i];
        expect(cue.index, i + 1);
        expect(cue.translation, '<TRANS> word $i');
        expect(cue.start, Duration(seconds: i + 1));
      }
      expect(outcome.report.totalUsage.promptTokens, greaterThan(0));
    });

    test('chains memory across chunks (system prompt includes memory)', () async {
      final client = FakeLlmClient();
      final pipeline = TranslationPipeline(
        client: client,
        chunker: const SubtitleChunker(),
      );
      final subtitle = Subtitle(
        cues: List.generate(20, (i) => _cue(i + 1, 'x' * 60)),
      );
      // Small budget forces multiple chunks.
      final outcome = await pipeline.translate(
        subtitle: subtitle,
        settings: settings,
        glossary: const Glossary(),
      );
      expect(outcome.hasFailures, isFalse);
      // Some later system prompt must contain the memory note.
      var sawMemoryInSystem = false;
      for (final call in client.calls) {
        final system = call.firstWhere(
          (m) => m.role == 'system',
          orElse: () => const ChatMessage(role: '', content: ''),
        );
        if (system.content.contains('Context from previous parts')) {
          sawMemoryInSystem = true;
        }
      }
      expect(sawMemoryInSystem, isTrue);
    });

    test('injects glossary into the system prompt', () async {
      final client = FakeLlmClient();
      final pipeline = TranslationPipeline(
        client: client,
        chunker: const SubtitleChunker(),
      );
      const glossary = Glossary(
        entries: [
          GlossaryEntry(term: 'Sarah', translation: 'سارا'),
        ],
      );
      final subtitle = Subtitle(cues: [_cue(1, 'Hello Sarah')]);
      await pipeline.translate(
        subtitle: subtitle,
        settings: settings,
        glossary: glossary,
      );
      final system = client.calls.first.firstWhere((m) => m.role == 'system');
      expect(system.content, contains('Sarah'));
      expect(system.content, contains('سارا'));
    });

    test('keeps source text and flags chunk when response is empty', () async {
      final client = FakeLlmClient(failChunks: 1);
      final pipeline = TranslationPipeline(
        client: client,
        chunker: const SubtitleChunker(),
      );
      final subtitle = Subtitle(
        cues: List.generate(5, (i) => _cue(i + 1, 'word $i')),
      );
      final outcome = await pipeline.translate(
        subtitle: subtitle,
        settings: settings,
        glossary: const Glossary(),
      );
      expect(outcome.hasFailures, isTrue);
      // Cues still carry source text (translation null).
      expect(outcome.subtitle.cues.first.translation, isNull);
    });

    test('respects existing translations (skip translated chunks)', () async {
      final client = FakeLlmClient();
      final pipeline = TranslationPipeline(
        client: client,
        chunker: const SubtitleChunker(),
      );
      final subtitle = Subtitle(cues: [_cue(1, 'word'), _cue(2, 'word')]);
      final outcome = await pipeline.translate(
        subtitle: subtitle,
        settings: settings,
        glossary: const Glossary(),
        existingTranslations: const {1: 'already'},
      );
      expect(outcome.subtitle.cues[0].translation, 'already');
      expect(outcome.subtitle.cues[1].translation, '<TRANS> word');
    });

    test('reports cost estimate when rates are set', () async {
      final client = FakeLlmClient();
      final pipeline = TranslationPipeline(
        client: client,
        chunker: const SubtitleChunker(),
      );
      final subtitle = Subtitle(cues: [_cue(1, 'word')]);
      final outcome = await pipeline.translate(
        subtitle: subtitle,
        settings: const AppSettings(
          model: 'test-model',
          targetLanguage: 'fa',
          maxTokensPerChunk: 200,
          promptRatePerMillion: 0.5,
          completionRatePerMillion: 1.5,
        ),
        glossary: const Glossary(),
      );
      expect(outcome.report.approxCostUsd, greaterThan(0));
    });
  });
}
