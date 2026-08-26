import 'package:meta/meta.dart';

/// A single subtitle entry with a start/end time and text.
@immutable
class SubtitleCue {
  const SubtitleCue({
    required this.index,
    required this.start,
    required this.end,
    required this.text,
    this.translation,
  });

  final int index;
  final Duration start;
  final Duration end;
  final String text;

  /// Translated text; null means not translated yet.
  final String? translation;

  SubtitleCue copyWith({
    int? index,
    Duration? start,
    Duration? end,
    String? text,
    String? translation,
    bool clearTranslation = false,
  }) {
    return SubtitleCue(
      index: index ?? this.index,
      start: start ?? this.start,
      end: end ?? this.end,
      text: text ?? this.text,
      translation:
          clearTranslation ? null : (translation ?? this.translation),
    );
  }

  @override
  String toString() {
    return 'SubtitleCue($index, ${formatDuration(start)} --> '
        '${formatDuration(end)}, "$text")';
  }
}

/// A parsed subtitle document.
@immutable
class Subtitle {
  const Subtitle({required this.cues});

  final List<SubtitleCue> cues;

  int get length => cues.length;

  bool get isTranslated => cues.every((c) => c.translation != null);
}

/// Formats a [Duration] as `HH:MM:SS,mmm`.
String formatDuration(Duration d) {
  final h = d.inHours.toString().padLeft(2, '0');
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  final ms = (d.inMilliseconds % 1000).toString().padLeft(3, '0');
  return '$h:$m:$s,$ms';
}

/// Parses a timestamp like `00:01:02,345` into a [Duration].
///
/// Accepts both 2 and 3 digit millisecond precision and `.` separators.
Duration parseTimestamp(String input) {
  final t = input.trim().replaceAll('.', ',');
  final parts = t.split(':');
  if (parts.length != 3) {
    throw FormatException('Invalid timestamp: "$input"');
  }
  final h = int.parse(parts[0]);
  final m = int.parse(parts[1]);
  final msPart = parts[2];
  final s = int.parse(msPart.split(',')[0]);
  var ms = 0;
  if (msPart.contains(',')) {
    final frac = msPart.split(',')[1];
    ms = int.parse(frac.padRight(3, '0').substring(0, 3));
  }
  return Duration(hours: h, minutes: m, seconds: s, milliseconds: ms);
}
