import '../../models/glossary.dart';

/// Builds prompts for the translation pipeline.
class PromptBuilder {
  const PromptBuilder();

  /// The system prompt describing the translator role and constraints.
  String systemPrompt({
    required String targetLanguage,
    required String sourceLanguage,
    required Glossary glossary,
    String memory = '',
  }) {
    final buffer = StringBuffer()
      ..writeln('You are a professional subtitle translator.')
      ..writeln(
        'Translate the given subtitle lines from ${_languageLabel(sourceLanguage)} '
        'to ${_languageLabel(targetLanguage)}.',
      )
      ..writeln('Rules:')
      ..writeln('- Keep the original meaning and natural tone.')
      ..writeln('- Do not translate the line numbers.')
      ..writeln('- Do not add, remove or reorder lines.')
      ..writeln(
        '- If a line is untranslatable (e.g. only numbers or music notes), '
        'keep it as-is.',
      )
      ..writeln(
        '- Respond ONLY with the translated lines in the format '
        '"N: translated text", one per line, nothing else.',
      );

    if (sourceLanguage.isNotEmpty) {
      buffer.writeln(
        '\nSource language: ${_languageLabel(sourceLanguage)}',
      );
    }

    final glossaryBlock = glossary.toPromptBlock();
    if (glossaryBlock.isNotEmpty) {
      buffer.writeln('\n$glossaryBlock');
    }

    if (memory.isNotEmpty) {
      buffer.writeln(
        '\nContext from previous parts (keep names, terms and style '
        'consistent with these):\n$memory',
      );
    }

    return buffer.toString();
  }

  /// The user prompt containing the numbered source lines of one chunk.
  String chunkPrompt({
    required List<String> numberedLines,
  }) {
    return 'Translate these subtitle lines:\n'
        '${numberedLines.join('\n')}';
  }

  /// Numbered source lines like `1: <text>`.
  List<String> numberLines(List<String> texts) {
    return [
      for (var i = 0; i < texts.length; i++) '${i + 1}: ${texts[i]}',
    ];
  }

  /// Prompt asking the model to summarize key terms/names/style for memory.
  String memoryPrompt({
    required String sourceText,
    required String translatedText,
    required String glossaryBlock,
  }) {
    final buffer = StringBuffer()
      ..writeln(
        'Here is a subtitle chunk (original and translated). Extract a compact '
        'memory note to keep future chunks consistent.',
      )
      ..writeln('- List proper nouns (names, places) and how they were translated.')
      ..writeln('- Note the tone/style decisions (formal/informal, dialect).')
      ..writeln('- Keep it under 120 words.')
      ..writeln('- Reply with ONLY the memory note, no preamble.')
      ..writeln()
      ..writeln('Original:\n$sourceText')
      ..writeln('\nTranslated:\n$translatedText');
    if (glossaryBlock.isNotEmpty) {
      buffer.writeln('\nGlossary in use:\n$glossaryBlock');
    }
    return buffer.toString();
  }

  String _languageLabel(String lang) {
    if (lang.isEmpty) return 'the source language';
    return lang;
  }
}
