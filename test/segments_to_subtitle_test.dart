import 'package:flutter_test/flutter_test.dart';
import 'package:subtitle_ai_translator/models/stt.dart';
import 'package:subtitle_ai_translator/services/stt/segments_to_subtitle.dart';

void main() {
  test('converts segments to cues with 1-based indexes and timings', () {
    final subtitle = segmentsToSubtitle([
      const SttSegment(
        index: 0,
        start: Duration(seconds: 1),
        end: Duration(seconds: 3, milliseconds: 500),
        text: 'First',
      ),
      const SttSegment(
        index: 1,
        start: Duration(seconds: 3, milliseconds: 500),
        end: Duration(seconds: 6),
        text: 'Second',
      ),
    ]);

    expect(subtitle.cues, hasLength(2));
    expect(subtitle.cues[0].index, 1);
    expect(subtitle.cues[0].text, 'First');
    expect(subtitle.cues[0].start, const Duration(seconds: 1));
    expect(subtitle.cues[0].end,
        const Duration(seconds: 3, milliseconds: 500));
    expect(subtitle.cues[1].index, 2);
    expect(subtitle.cues[1].text, 'Second');
  });

  test('returns an empty subtitle for no segments', () {
    final subtitle = segmentsToSubtitle([]);
    expect(subtitle.cues, isEmpty);
  });
}
