import 'package:flutter_test/flutter_test.dart';
import 'package:subtitle_ai_translator/models/subtitle.dart';
import 'package:subtitle_ai_translator/services/subtitle_parser/srt_parser.dart';

void main() {
  group('SrtParser', () {
    const parser = SrtParser();

    test('parses a basic SRT file', () {
      const content = '1\n'
          '00:00:01,000 --> 00:00:04,000\n'
          'Hello world\n'
          '\n'
          '2\n'
          '00:00:05,000 --> 00:00:08,500\n'
          'Second line here\n';
      final sub = parser.parse(content);
      expect(sub.cues, hasLength(2));
      expect(sub.cues[0].index, 1);
      expect(sub.cues[0].start, const Duration(seconds: 1));
      expect(sub.cues[0].end, const Duration(seconds: 4));
      expect(sub.cues[0].text, 'Hello world');
      expect(sub.cues[1].index, 2);
      expect(sub.cues[1].end, const Duration(milliseconds: 8500));
      expect(sub.cues[1].text, 'Second line here');
    });

    test('handles BOM and CRLF', () {
      const content = '\uFEFF1\r\n'
          '00:00:00,500 --> 00:00:02,000\r\n'
          'With BOM\r\n'
          '\r\n';
      final sub = parser.parse(content);
      expect(sub.cues, hasLength(1));
      expect(sub.cues[0].text, 'With BOM');
    });

    test('handles 2-digit millisecond precision', () {
      const content = '1\n'
          '00:00:01,00 --> 00:00:02,00\n'
          'Short ms\n';
      final sub = parser.parse(content);
      expect(sub.cues[0].start, const Duration(milliseconds: 1000));
      expect(sub.cues[0].end, const Duration(milliseconds: 2000));
    });

    test('handles dot separator', () {
      const content = '1\n'
          '00:00:01.500 --> 00:00:02.500\n'
          'Dot sep\n';
      final sub = parser.parse(content);
      expect(sub.cues[0].start, const Duration(milliseconds: 1500));
    });

    test('handles multiline text', () {
      const content = '1\n'
          '00:00:01,000 --> 00:00:04,000\n'
          'First line\n'
          'Second line\n'
          '\n'
          '2\n'
          '00:00:05,000 --> 00:00:06,000\n'
          'Only one\n';
      final sub = parser.parse(content);
      expect(sub.cues[0].text, 'First line\nSecond line');
    });

    test('tolerates missing blank lines between cues', () {
      const content = '1\n'
          '00:00:01,000 --> 00:00:02,000\n'
          'First\n'
          '2\n'
          '00:00:03,000 --> 00:00:04,000\n'
          'Second\n';
      final sub = parser.parse(content);
      expect(sub.cues, hasLength(2));
      expect(sub.cues[1].text, 'Second');
    });

    test('keeps HTML tags in source text', () {
      const content = '1\n'
          '00:00:01,000 --> 00:00:02,000\n'
          '<i>Italic</i> and <b>bold</b>\n';
      final sub = parser.parse(content);
      expect(sub.cues[0].text, '<i>Italic</i> and <b>bold</b>');
    });

    test('throws FormatException on empty input', () {
      expect(() => parser.parse(''), throwsFormatException);
      expect(() => parser.parse('   \n\n'), throwsFormatException);
    });

    test('throws FormatException on bad timestamp', () {
      const content = '1\n'
          '00:00:01,000 --> not-a-time\n'
          'text\n';
      expect(() => parser.parse(content), throwsFormatException);
    });

    test('ignores trailing garbage after last cue', () {
      const content = '1\n'
          '00:00:01,000 --> 00:00:02,000\n'
          'Only cue\n'
          '\n'
          'this is not a cue\n';
      final sub = parser.parse(content);
      expect(sub.cues, hasLength(1));
    });

    test('parses 25+ cues for batch files', () {
      final buffer = StringBuffer();
      for (var i = 1; i <= 30; i++) {
        buffer.writeln('$i');
        buffer.writeln(
          '00:00:${i.toString().padLeft(2, '0')},000 --> '
          '00:00:${(i + 1).toString().padLeft(2, '0')},000',
        );
        buffer.writeln('Cue number $i');
        buffer.writeln();
      }
      final sub = parser.parse(buffer.toString());
      expect(sub.cues, hasLength(30));
      expect(sub.cues.last.index, 30);
    });
  });

  group('SrtWriter', () {
    const writer = SrtWriter();

    test('round-trips parsed content', () {
      const content = '1\n'
          '00:00:01,000 --> 00:00:04,000\n'
          'Hello world\n'
          '\n'
          '2\n'
          '00:00:05,000 --> 00:00:08,500\n'
          'Second line here\n';
      final sub = const SrtParser().parse(content);
      final rebuilt = writer.build(sub);
      expect(rebuilt, content);
    });

    test('uses translations when requested', () {
      const sub = Subtitle(
        cues: [
          SubtitleCue(
            index: 1,
            start: Duration(seconds: 1),
            end: Duration(seconds: 2),
            text: 'Hello',
            translation: 'سلام',
          ),
        ],
      );
      final out = writer.build(sub, useTranslations: true);
      expect(out, contains('سلام'));
      expect(out, contains('00:00:01,000 --> 00:00:02,000'));
      expect(out, isNot(contains('Hello')));
    });

    test('falls back to source when translation is null', () {
      const sub = Subtitle(
        cues: [
          SubtitleCue(
            index: 1,
            start: Duration(seconds: 1),
            end: Duration(seconds: 2),
            text: 'Original',
          ),
        ],
      );
      final out = writer.build(sub, useTranslations: true);
      expect(out, contains('Original'));
    });
  });

  group('formatDuration / parseTimestamp', () {
    test('formats durations correctly', () {
      expect(
        formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3, milliseconds: 400)),
        '01:02:03,400',
      );
    });

    test('parses timestamps with 2/3 digit ms', () {
      expect(parseTimestamp('00:00:01,5').inMilliseconds, 1500);
      expect(parseTimestamp('00:00:01,50').inMilliseconds, 1500);
      expect(parseTimestamp('00:00:01,500').inMilliseconds, 1500);
      expect(parseTimestamp('00:00:01.500').inMilliseconds, 1500);
    });
  });
}
