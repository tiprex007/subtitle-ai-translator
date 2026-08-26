/// A glossary entry: a term that must always be translated to a fixed value.
class GlossaryEntry {
  const GlossaryEntry({
    required this.term,
    required this.translation,
  });

  final String term;
  final String translation;

  Map<String, dynamic> toJson() => {'term': term, 'translation': translation};

  factory GlossaryEntry.fromJson(Map<String, dynamic> json) {
    return GlossaryEntry(
      term: json['term'] as String? ?? '',
      translation: json['translation'] as String? ?? '',
    );
  }
}

/// An ordered glossary used across all chunks of a job.
class Glossary {
  const Glossary({this.entries = const []});

  final List<GlossaryEntry> entries;

  bool get isEmpty => entries.isEmpty;

  Glossary add(GlossaryEntry entry) {
    return Glossary(entries: [...entries, entry]);
  }

  Glossary remove(String term) {
    return Glossary(
      entries: entries.where((e) => e.term != term).toList(),
    );
  }

  String? translationFor(String term) {
    for (final e in entries) {
      if (e.term.toLowerCase() == term.toLowerCase()) {
        return e.translation;
      }
    }
    return null;
  }

  /// A compact, prompt-ready glossary block. Returns an empty string when empty.
  String toPromptBlock() {
    if (isEmpty) return '';
    final lines = entries
        .map((e) => '"${e.term}" -> "${e.translation}"')
        .join('\n');
    return 'Translation glossary (always use these exact translations):\n$lines';
  }

  Map<String, dynamic> toJson() =>
      {'entries': entries.map((e) => e.toJson()).toList()};

  factory Glossary.fromJson(Map<String, dynamic> json) {
    final raw = json['entries'] as List<dynamic>? ?? const [];
    return Glossary(
      entries: raw
          .map((e) => GlossaryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
