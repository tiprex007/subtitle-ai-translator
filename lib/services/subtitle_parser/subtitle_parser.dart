import '../../models/subtitle.dart';

/// Parses subtitle content into a [Subtitle].
abstract class SubtitleParser {
  /// Parses [content] into a [Subtitle]. Throws [FormatException] with a
  /// friendly message when the content cannot be parsed.
  Subtitle parse(String content);
}

/// Builds subtitle content from a [Subtitle].
abstract class SubtitleWriter {
  /// Serializes [subtitle] into file content. When [useTranslations] is true,
  /// cue text is replaced by the translated text.
  String build(Subtitle subtitle, {bool useTranslations = false});
}
