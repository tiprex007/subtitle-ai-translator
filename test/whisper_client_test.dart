import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:subtitle_ai_translator/models/stt.dart';
import 'package:subtitle_ai_translator/services/stt/whisper_client.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('whisper_test');
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  String writeAudio(String name, List<int> bytes) {
    final f = File('${tempDir.path}/$name');
    f.writeAsBytesSync(bytes);
    return f.path;
  }

  String okJson() => jsonEncode({
        'text': 'Hello world.',
        'segments': [
          {'id': 0, 'start': 0.0, 'end': 1.2, 'text': 'Hello'},
          {'id': 1, 'start': 1.2, 'end': 2.5, 'text': ' world.'},
        ],
      });

  test('sends a multipart request and parses verbose_json segments',
      () async {
    late http.Request captured;
    final mock = MockClient((request) async {
      captured = request;
      return http.Response(okJson(), 200);
    });

    final client = WhisperClient(
      baseUrl: 'https://example.com/v1',
      apiKey: 'secret',
      httpClient: mock,
    );
    final path = writeAudio('clip.wav', [1, 2, 3]);

    final segments = await client.transcribe(
      filePath: path,
      model: 'whisper-1',
      language: 'en',
    );

    expect(captured.url.toString(),
        'https://example.com/v1/audio/transcriptions');
    expect(captured.headers['authorization'], 'Bearer secret');
    expect(captured.headers['content-type'], contains('multipart/form-data'));
    final body = utf8.decode(captured.bodyBytes, allowMalformed: true);
    expect(body, contains('name="model"'));
    expect(body, contains('whisper-1'));
    expect(body, contains('name="response_format"'));
    expect(body, contains('verbose_json'));
    expect(body, contains('name="language"'));
    expect(body, contains('clip.wav'));

    expect(segments, hasLength(2));
    expect(segments[0].text, 'Hello');
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, const Duration(milliseconds: 1200));
    expect(segments[1].text, 'world.');
  });

  test('omits language field when empty and falls back to plain text',
      () async {
    final mock = MockClient((request) async {
      final body = utf8.decode(request.bodyBytes, allowMalformed: true);
      expect(body, isNot(contains('name="language"')));
      return http.Response(
        jsonEncode({'text': 'Only the joined text.'}),
        200,
      );
    });

    final client = WhisperClient(
      baseUrl: 'https://example.com/v1',
      apiKey: 'secret',
      httpClient: mock,
    );
    final path = writeAudio('clip.wav', [1, 2, 3]);

    final segments = await client.transcribe(filePath: path, model: 'whisper-1');

    expect(segments, hasLength(1));
    expect(segments.single.text, 'Only the joined text.');
  });

  test('rejects files over the upload limit', () async {
    final client = WhisperClient(
      baseUrl: 'https://example.com/v1',
      apiKey: 'secret',
      maxFileBytes: 1024,
    );
    final path = writeAudio('big.wav', List<int>.filled(2048, 0));

    expect(
      () => client.transcribe(filePath: path, model: 'whisper-1'),
      throwsA(isA<SttException>().having(
        (e) => e.message,
        'message',
        contains('upload limit'),
      )),
    );
  });

  test('throws SttException on API error with status code', () async {
    final mock = MockClient((request) async =>
        http.Response(jsonEncode({'error': 'invalid api key'}), 401));

    final client = WhisperClient(
      baseUrl: 'https://example.com/v1',
      apiKey: 'secret',
      httpClient: mock,
    );
    final path = writeAudio('clip.wav', [1, 2, 3]);

    expect(
      () => client.transcribe(filePath: path, model: 'whisper-1'),
      throwsA(isA<SttException>()
          .having((e) => e.statusCode, 'statusCode', 401)
          .having((e) => e.message, 'message', contains('invalid api key'))),
    );
  });

  test('retries on 429 and then succeeds', () async {
    var calls = 0;
    final mock = MockClient((request) async {
      calls++;
      if (calls <= 2) return http.Response('rate limited', 429);
      return http.Response(okJson(), 200);
    });

    final client = WhisperClient(
      baseUrl: 'https://example.com/v1',
      apiKey: 'secret',
      httpClient: mock,
      maxRetries: 3,
    );
    final path = writeAudio('clip.wav', [1, 2, 3]);

    final segments = await client.transcribe(filePath: path, model: 'whisper-1');

    expect(calls, greaterThanOrEqualTo(3));
    expect(segments, isNotEmpty);
  });
}
