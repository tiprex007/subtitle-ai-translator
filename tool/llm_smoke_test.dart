import 'package:flutter_test/flutter_test.dart';

import 'package:subtitle_ai_translator/models/app_settings.dart';
import 'package:subtitle_ai_translator/models/glossary.dart';
import 'package:subtitle_ai_translator/services/chunker/subtitle_chunker.dart';
import 'package:subtitle_ai_translator/services/llm/llm_client.dart';
import 'package:subtitle_ai_translator/services/llm/openai_compatible_client.dart';
import 'package:subtitle_ai_translator/services/pipeline/translation_pipeline.dart';
import 'package:subtitle_ai_translator/services/subtitle_parser/srt_parser.dart';

const _sampleSrt = '''
1
00:00:01,000 --> 00:00:04,000
Hello everyone and welcome to the channel.

2
00:00:04,500 --> 00:00:08,000
Today I will show you how to make a perfect cup of tea.

3
00:00:08,500 --> 00:00:12,000
Remember to subscribe and press the bell icon.
''';

void main() {
  test(
    'real OpenRouter run through the app pipeline',
    () async {
      const apiKey = String.fromEnvironment('OR_API_KEY');
      expect(apiKey, isNotEmpty, reason: 'Pass --dart-define=OR_API_KEY=...');
      const model = String.fromEnvironment('OR_MODEL');

      final settings = AppSettings(
        baseUrl: 'https://openrouter.ai/api/v1',
        apiKey: apiKey,
        model: model.isEmpty ? defaultModel : model,
        targetLanguage: 'fa',
        maxTokensPerChunk: 1000,
      );

      final subtitle = const SrtParser().parse(_sampleSrt);
      expect(subtitle.cues, hasLength(3));

      final client = OpenAiCompatibleClient(
        baseUrl: settings.baseUrl,
        apiKey: settings.apiKey,
        timeout: const Duration(minutes: 2),
      );
      final pipeline = TranslationPipeline(
        client: client,
        chunker: const SubtitleChunker(),
      );

      final outcome = await pipeline.translate(
        subtitle: subtitle,
        settings: settings,
        glossary: const Glossary(),
      );

      for (final cue in outcome.subtitle.cues) {
        // ignore: avoid_print
        print('cue ${cue.index} | ${cue.text} => ${cue.translation}');
      }
      // ignore: avoid_print
      final u = outcome.report.totalUsage;
      // ignore: avoid_print
      print('tokens: ${u.promptTokens} prompt + ${u.completionTokens} completion');

      final missing = outcome.subtitle.cues
          .where((c) => (c.translation ?? '').trim().isEmpty)
          .toList();

      if (missing.isNotEmpty) {
        final raw = await client.chat(
          model: settings.model,
          messages: [
            const ChatMessage(
              role: 'user',
              content:
                  'Translate to Persian: "Hello everyone and welcome to my channel."',
            ),
          ],
          maxTokens: 1000,
        );
        // ignore: avoid_print
        print('raw response.content=${raw.content}');
      }

      expect(missing, isEmpty,
          reason: 'Model openrouter/free returned unusable/empty output.');
      client.dispose();
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
