import '../../models/stt.dart';
import '../../models/subtitle.dart';

/// Converts timed STT segments into a [Subtitle] so the existing SRT
/// translation pipeline can be reused unchanged.
Subtitle segmentsToSubtitle(List<SttSegment> segments) {
  final cues = <SubtitleCue>[];
  for (var i = 0; i < segments.length; i++) {
    final s = segments[i];
    cues.add(SubtitleCue(
      index: i + 1,
      start: s.start,
      end: s.end,
      text: s.text,
    ));
  }
  return Subtitle(cues: cues);
}
