import '../../models/subtitle.dart';
import 'subtitle_parser.dart';

/// SRT (SubRip) parser and writer.
///
/// Tolerant to common real-world variations:
/// - optional UTF-8 BOM
/// - CRLF or LF line endings
/// - 2- or 3-digit millisecond precision, `.` or `,` separators
/// - missing blank lines between cues
/// - HTML tags inside text
class SrtParser implements SubtitleParser {
  const SrtParser();

  @override
  Subtitle parse(String content) {
    final cues = <SubtitleCue>[];
    // Strip UTF-8 BOM and normalize line endings.
    var text = content.replaceFirst('\uFEFF', '');
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    final lines = text.split('\n');
    var i = 0;
    var cueCount = 0;

    while (i < lines.length) {
      final line = lines[i].trim();

      if (line.isEmpty) {
        i++;
        continue;
      }

      // Cue index (optional; tolerate missing or non-numeric lines).
      var index = cueCount + 1;
      final firstIsNumber = _isInt(line);
      if (firstIsNumber) {
        index = int.parse(line);
      }

      // Find the timestamp line starting from current position.
      int? timeIdx;
      for (var j = i; j < lines.length; j++) {
        if (lines[j].contains('-->')) {
          timeIdx = j;
          break;
        }
        if (lines[j].trim().isEmpty) {
          break; // blank line: no timestamp here
        }
      }

      if (timeIdx == null) {
        break; // no more cues; ignore trailing garbage
      }

      final timeLine = lines[timeIdx].trim();
      final m = RegExp(r'^(\S+)\s*-->\s*(\S+)').firstMatch(timeLine);
      if (m == null) {
        throw FormatException(
          'Invalid timestamp line at line ${timeIdx + 1}: "$timeLine"',
        );
      }

      final start = parseTimestamp(m.group(1)!);
      final end = parseTimestamp(m.group(2)!);

      // Collect text lines until a blank line or the next cue start.
      final textLines = <String>[];
      var j = timeIdx + 1;
      while (j < lines.length) {
        final l = lines[j];
        if (_looksLikeCueStart(lines, j)) {
          break;
        }
        if (l.trim().isEmpty) {
          // Stop if the next non-empty line looks like the next cue
          // (number followed by a timestamp), to tolerate missing blanks.
          var k = j;
          while (k < lines.length && lines[k].trim().isEmpty) {
            k++;
          }
          if (k < lines.length && _looksLikeCueStart(lines, k)) {
            break;
          }
          j++;
          continue;
        }
        textLines.add(l);
        j++;
      }

      cues.add(SubtitleCue(
        index: index,
        start: start,
        end: end,
        text: textLines.join('\n').trim(),
      ));
      cueCount++;
      i = j;
    }

    if (cues.isEmpty) {
      throw const FormatException('No subtitle cues found in the file.');
    }

    return Subtitle(cues: cues);
  }

  bool _isInt(String s) => int.tryParse(s) != null;

  bool _looksLikeCueStart(List<String> lines, int idx) {
    // A number followed by a line containing '-->'.
    if (!_isInt(lines[idx].trim())) return false;
    for (var j = idx + 1; j < lines.length; j++) {
      if (lines[j].contains('-->')) return true;
      if (lines[j].trim().isEmpty) return false;
    }
    return false;
  }
}

class SrtWriter implements SubtitleWriter {
  const SrtWriter();

  @override
  String build(Subtitle subtitle, {bool useTranslations = false}) {
    final buffer = StringBuffer();
    for (var i = 0; i < subtitle.cues.length; i++) {
      final cue = subtitle.cues[i];
      if (i > 0) buffer.writeln();
      buffer.writeln(cue.index);
      buffer.writeln(
        '${formatDuration(cue.start)} --> ${formatDuration(cue.end)}',
      );
      final text = useTranslations && cue.translation != null
          ? cue.translation!
          : cue.text;
      buffer.writeln(text);
    }
    return buffer.toString();
  }
}
