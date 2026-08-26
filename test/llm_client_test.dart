import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:subtitle_ai_translator/services/llm/llm_client.dart';
import 'package:subtitle_ai_translator/services/llm/openai_compatible_client.dart';

void main() {
  group('OpenAiCompatibleClient', () {
    test('lists models from /models', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/v1/models');
        expect(request.headers['Authorization'], 'Bearer test-key');
        return http.Response(
          jsonEncode({
            'data': [
              {'id': 'model-a'},
              {'id': 'model-b'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'test-key',
        httpClient: mock,
      );
      final models = await client.listModels();
      expect(models.map((m) => m.id), ['model-a', 'model-b']);
      client.dispose();
    });

    test('chat sends correct payload and parses usage', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/v1/chat/completions');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['model'], 'my-model');
        expect(body['messages'], hasLength(2));
        expect(body['temperature'], 0.3);
        expect(body['max_tokens'], 1000);
        return http.Response(
          jsonEncode({
            'id': 'x',
            'model': 'my-model',
            'choices': [
              {'message': {'role': 'assistant', 'content': 'سلام دنیا'}},
            ],
            'usage': {'prompt_tokens': 100, 'completion_tokens': 50},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'test-key',
        httpClient: mock,
      );
      final resp = await client.chat(
        model: 'my-model',
        messages: const [
          ChatMessage(role: 'system', content: 'be a translator'),
          ChatMessage(role: 'user', content: 'hello'),
        ],
        maxTokens: 1000,
      );
      expect(resp.content, 'سلام دنیا');
      expect(resp.promptTokens, 100);
      expect(resp.completionTokens, 50);
      expect(resp.hasUsage, isTrue);
      client.dispose();
    });

    test('retries on 429 with Retry-After', () async {
      var calls = 0;
      final mock = MockClient((request) async {
        calls++;
        if (calls < 3) {
          return http.Response(
            jsonEncode({'error': 'rate limited'}),
            429,
            headers: {'retry-after': '1'},
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': {'role': 'assistant', 'content': 'ok'}},
            ],
            'usage': {'prompt_tokens': 1, 'completion_tokens': 1},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'k',
        httpClient: mock,
        maxRetries: 3,
      );
      final resp = await client.chat(
        model: 'm',
        messages: const [ChatMessage(role: 'user', content: 'hi')],
      );
      expect(resp.content, 'ok');
      expect(calls, 3);
      client.dispose();
    });

    test('throws LlmException on 400 with body excerpt', () async {
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({'error': {'message': 'invalid model name'}}),
          400,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'k',
        httpClient: mock,
      );
      expect(
        () => client.chat(
          model: 'm',
          messages: const [ChatMessage(role: 'user', content: 'hi')],
        ),
        throwsA(isA<LlmException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.isServerError, 'isServerError', isFalse)),
      );
      client.dispose();
    });

    test('normalizes trailing slash in base URL', () async {
      final mock = MockClient((request) async {
        expect(request.url.path, '/v1/chat/completions');
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': {'role': 'assistant', 'content': 'ok'}},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1/',
        apiKey: 'k',
        httpClient: mock,
      );
      final resp = await client.chat(
        model: 'm',
        messages: const [ChatMessage(role: 'user', content: 'hi')],
      );
      expect(resp.content, 'ok');
      client.dispose();
    });
  });
}
