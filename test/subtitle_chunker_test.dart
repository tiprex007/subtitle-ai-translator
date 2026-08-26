import 'package:flutter_test/flutter_test.dart';
import 'package:subtitle_ai_translator/models/subtitle.dart';
import 'package:subtitle_ai_translator/services/chunker/subtitle_chunker.dart';

SubtitleCue _cue(int index, String text) => SubtitleCue(
      index: index,
      start: Duration(seconds: index),
      end: Duration(seconds: index + 1),
      text: text,
    );

void main() {
  group('SubtitleChunker', () {
    test('returns empty for empty cues', () {
      const chunker = SubtitleChunker();
      expect(chunker.chunk([], budgetTokens: 1000), isEmpty);
    });

    test('single chunk when everything fits', () {
      const chunker = SubtitleChunker();
      final cues = List.generate(10, (i) => _cue(i + 1, 'word $i'));
      final chunks = chunker.chunk(cues, budgetTokens: 1000);
      expect(chunks, hasLength(1));
      expect(chunks.first, hasLength(10));
    });

    test('splits by token budget', () {
      // "word NNNN..." ~ 1 token per 4 chars; 50 chars/cue ~ 12-13 tokens.
      const chunker = SubtitleChunker();
      final cues =
          List.generate(10, (i) => _cue(i + 1, 'x' * 50));
      final chunks = chunker.chunk(cues, budgetTokens: 100);
      expect(chunks.length, greaterThan(1));
      // Every chunk except an oversized single cue must stay within budget.
      for (final chunk in chunks) {
        if (chunk.length == 1) continue;
        final tokens = chunk.fold<int>(0, (sum, c) {
          return sum + defaultTokenEstimator(c.text) + 2;
        });
        expect(tokens + chunker.reservedOverheadTokens, lessThanOrEqualTo(100));
      }
    });

    test('oversized single cue is emitted alone', () {
      const chunker = SubtitleChunker();
      final cues = [_cue(1, 'x' * 5000)];
      final chunks = chunker.chunk(cues, budgetTokens: 100);
      expect(chunks, hasLength(1));
      expect(chunks.first, hasLength(1));
      expect(chunks.first.first.index, 1);
    });

    test('preserves ordering across chunks', () {
      const chunker = SubtitleChunker();
      final cues =
          List.generate(50, (i) => _cue(i + 1, 'y' * 60));
      final chunks = chunker.chunk(cues, budgetTokens: 120);
      final flat = chunks.expand((c) => c).map((c) => c.index).toList();
      expect(flat, List.generate(50, (i) => i + 1));
    });

    test('does not split a cue across chunks', () {
      const chunker = SubtitleChunker();
      final cues = List.generate(20, (i) => _cue(i + 1, 'z' * 40));
      final chunks = chunker.chunk(cues, budgetTokens: 90);
      for (final chunk in chunks) {
        final indexes = chunk.map((c) => c.index).toList();
        final sorted = [...indexes]..sort();
        expect(indexes, sorted);
      }
    });

    test('handles small budgets with many cues', () {
      const chunker = SubtitleChunker();
      final cues = List.generate(100, (i) => _cue(i + 1, 'a' * 20));
      final chunks = chunker.chunk(cues, budgetTokens: 32);
      expect(chunks.length, greaterThanOrEqualTo(50));
    });
  });

  test('defaultTokenEstimator is conservative', () {
    expect(defaultTokenEstimator(''), 0);
    expect(defaultTokenEstimator('a'), 1);
    expect(defaultTokenEstimator('abc'), 1);
    expect(defaultTokenEstimator('abcd'), 1);
    expect(defaultTokenEstimator('abcdefgh'), 2);
    expect(defaultTokenEstimator('Hello world, this is a test.'), greaterThan(0));
  });
}
