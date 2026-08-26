import '../../models/subtitle.dart';

/// Estimates the number of tokens a piece of text consumes.
typedef TokenEstimator = int Function(String text);

/// A safe, conservative token estimate.
///
/// Roughly 4 characters per token for mixed text, and never returns 0 for
/// non-empty input. Over-estimates slightly so chunks stay within the model's
/// context window.
int defaultTokenEstimator(String text) {
  if (text.isEmpty) return 0;
  final chars = text.length;
  return (chars / 4).ceil();
}

/// Splits subtitle cues into chunks that fit within a token budget.
class SubtitleChunker {
  const SubtitleChunker({
    TokenEstimator estimator = defaultTokenEstimator,
    this.reservedOverheadTokens = 64,
  }) : _estimator = estimator;

  final TokenEstimator _estimator;

  /// Fixed tokens we reserve for the system prompt, memory and JSON framing so
  /// a chunk's real payload never silently exceeds the model window.
  final int reservedOverheadTokens;

  /// Chunks [cues] so that each chunk's text stays within [budgetTokens].
  ///
  /// A single cue larger than the budget is emitted alone (never split).
  List<List<SubtitleCue>> chunk(
    List<SubtitleCue> cues, {
    required int budgetTokens,
  }) {
    if (cues.isEmpty) return const [];
    final chunks = <List<SubtitleCue>>[];
    var current = <SubtitleCue>[];
    var currentTokens = 0;

    void flush() {
      if (current.isNotEmpty) {
        chunks.add(current);
        current = <SubtitleCue>[];
        currentTokens = 0;
      }
    }

    for (final cue in cues) {
      final cueTokens = _estimator(cue.text) + 2; // +2 for index/formatting
      if (current.isNotEmpty &&
          currentTokens + cueTokens + reservedOverheadTokens > budgetTokens) {
        flush();
      }
      if (cueTokens + reservedOverheadTokens > budgetTokens) {
        // Oversized single cue: emit alone.
        flush();
        chunks.add([cue]);
        continue;
      }
      current.add(cue);
      currentTokens += cueTokens;
    }
    flush();
    return chunks;
  }
}
