import 'package:flutter_test/flutter_test.dart';

import 'package:subtitle_ai_translator/models/app_settings.dart';

void main() {
  group('AppSettings defaults', () {
    test('defaults to OpenRouter and a free translation-capable model', () {
      const settings = AppSettings();
      expect(settings.baseUrl, defaultBaseUrl);
      expect(settings.model, defaultModel);
      expect(settings.apiKey, isEmpty);
      expect(settings.apiKeys, isEmpty);
      expect(settings.isConfigured, isFalse);
    });

    test('fromJson with missing/empty values applies OpenRouter defaults', () {
      final settings = AppSettings.fromJson(const {});
      expect(settings.baseUrl, defaultBaseUrl);
      expect(settings.model, defaultModel);
      expect(settings.apiKeys, isEmpty);

      final blank = AppSettings.fromJson(const {
        'baseUrl': '  ',
        'model': '',
      });
      expect(blank.baseUrl, defaultBaseUrl);
      expect(blank.model, defaultModel);
    });
  });

  group('AppSettings multi-key', () {
    test('legacy single apiKey round-trips into the key list', () {
      final settings = AppSettings.fromJson(const {'apiKey': 'legacy-key'});
      expect(settings.apiKey, 'legacy-key');
      expect(settings.apiKeys, ['legacy-key']);
      expect(settings.allKeys, ['legacy-key']);
    });

    test('apiKeys list is preserved in order and mirrored into apiKey', () {
      const settings = AppSettings(apiKeys: ['a', 'b', 'c']);
      expect(settings.apiKey, isEmpty); // const constructor does not mirror
      expect(settings.allKeys, ['a', 'b', 'c']);

      final parsed = AppSettings.fromJson(const {
        'apiKeys': ['a', 'b', 'c'],
      });
      expect(parsed.apiKey, 'a');
      expect(parsed.apiKeys, ['a', 'b', 'c']);
      expect(parsed.allKeys, ['a', 'b', 'c']);
    });

    test('copyWith(apiKeys:) keeps apiKey pointing at the first key', () {
      const base = AppSettings();
      final updated = base.copyWith(apiKeys: ['k1', 'k2']);
      expect(updated.apiKey, 'k1');
      expect(updated.apiKeys, ['k1', 'k2']);

      final replaced = updated.copyWith(apiKey: 'solo');
      expect(replaced.apiKey, 'solo');
      expect(replaced.allKeys, ['solo']);
    });

    test('copyWith clears keys with an empty list', () {
      final updated = const AppSettings().copyWith(apiKeys: ['k1', 'k2']);
      final cleared = updated.copyWith(apiKeys: const []);
      expect(cleared.apiKey, isEmpty);
      expect(cleared.apiKeys, isEmpty);
      expect(cleared.isConfigured, isFalse);
    });

    test('allKeys de-duplicates and trims', () {
      const settings = AppSettings(apiKey: 'dup', apiKeys: [' dup', 'dup', 'b']);
      expect(settings.allKeys, ['dup', 'b']);
    });

    test('toJson stores both apiKey mirror and apiKeys list', () {
      final settings = const AppSettings().copyWith(apiKeys: ['x', 'y']);
      final json = settings.toJson();
      expect(json['apiKey'], 'x');
      expect(json['apiKeys'], ['x', 'y']);

      final roundTrip = AppSettings.fromJson(json);
      expect(roundTrip.allKeys, ['x', 'y']);
      expect(roundTrip.baseUrl, settings.baseUrl);
      expect(roundTrip.model, settings.model);
    });
  });
}
