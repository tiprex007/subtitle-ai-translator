import 'package:flutter_test/flutter_test.dart';

import 'package:subtitle_ai_translator/services/llm/llm_client.dart';
import 'package:subtitle_ai_translator/services/llm/rotating_key_client.dart';

class _ScriptedClient implements LlmClient {
  _ScriptedClient(this.key, this.error);

  final String key;
  final LlmException? error;

  final List<String> calls = [];
  bool disposed = false;

  @override
  Future<List<LlmModel>> listModels() async {
    calls.add('list');
    if (error != null) throw error!;
    return [LlmModel(id: key)];
  }

  @override
  Future<ChatResponse> chat({
    required String model,
    required List<ChatMessage> messages,
    double temperature = 0.3,
    int? maxTokens,
  }) async {
    calls.add('chat:$model');
    if (error != null) throw error!;
    return ChatResponse(content: 'reply-from-$key', model: model);
  }

  @override
  void dispose() {
    disposed = true;
  }
}

void main() {
  ChatMessage msg(String role) => ChatMessage(role: role, content: 'hi');

  group('RotatingKeyClient', () {
    test('skips a rate-limited key and remembers the working one', () async {
      final clients = <String, _ScriptedClient>{};
      final rotating = RotatingKeyClient(
        keys: const ['a', 'b'],
        createClient: (key) => clients[key] = _ScriptedClient(
              key,
              key == 'a' ? const LlmException('limit', statusCode: 429) : null,
            ),
      );

      final first = await rotating.chat(
        model: 'm',
        messages: [msg('u')],
      );
      expect(first.content, 'reply-from-b');
      expect(clients['a']!.calls, contains('chat:m'));
      expect(clients['b']!.calls, contains('chat:m'));

      // Next call should start on the key that worked (b).
      final second = await rotating.chat(
        model: 'm2',
        messages: [msg('u')],
      );
      expect(second.content, 'reply-from-b');
      expect(clients['a']!.calls.where((c) => c.startsWith('chat')).length, 1);
    });

    test('server errors also rotate to the next key', () async {
      final clients = <String, _ScriptedClient>{};
      final rotating = RotatingKeyClient(
        keys: const ['a', 'b', 'c'],
        createClient: (key) => clients[key] = _ScriptedClient(
              key,
              key == 'a' ? const LlmException('boom', statusCode: 502) : null,
            ),
      );

      final models = await rotating.listModels();
      expect(models, const [LlmModel(id: 'b')]);
    });

    test('non-retriable errors are rethrown without trying other keys', () async {
      final clients = <String, _ScriptedClient>{};
      final rotating = RotatingKeyClient(
        keys: const ['a', 'b'],
        createClient: (key) => clients[key] = _ScriptedClient(
              key,
              key == 'a' ? const LlmException('bad request', statusCode: 400) : null,
            ),
      );

      await expectLater(
        rotating.chat(model: 'm', messages: [msg('u')]),
        throwsA(isA<LlmException>()),
      );
      expect(clients['b']!.calls, isEmpty);
    });

    test('when every key is rate-limited the error surfaces', () async {
      final rotating = RotatingKeyClient(
        keys: const ['a', 'b'],
        createClient: (_) => _ScriptedClient(
              '',
              const LlmException('limit', statusCode: 429),
            ),
      );

      await expectLater(
        rotating.chat(model: 'm', messages: [msg('u')]),
        throwsA(isA<LlmException>()),
      );
    });

    test('no keys throws a helpful error', () async {
      final rotating = RotatingKeyClient(keys: const [], createClient: (_) {
        throw StateError('should not be called');
      });
      await expectLater(
        rotating.chat(model: 'm', messages: [msg('u')]),
        throwsA(isA<LlmException>()),
      );
    });

    test('dispose closes every underlying client', () async {
      final clients = <String, _ScriptedClient>{};
      final rotating = RotatingKeyClient(
        keys: const ['a', 'b'],
        createClient: (key) =>
            clients[key] = _ScriptedClient(key, null),
      );
      rotating.dispose();
      expect(clients['a']!.disposed, isTrue);
      expect(clients['b']!.disposed, isTrue);
    });
  });
}
