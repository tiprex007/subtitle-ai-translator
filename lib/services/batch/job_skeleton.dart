import 'dart:io';

import '../../models/app_settings.dart';
import '../../models/job.dart';
import '../chunker/subtitle_chunker.dart';
import '../storage/job_store.dart';
import '../subtitle_parser/srt_parser.dart';

/// Persists the per-chunk skeleton of a job so the progress UI and resume
/// know the chunk boundaries before translation starts.
Future<void> persistChunkSkeleton({
  required JobStore jobStore,
  required TranslationJob job,
  required AppSettings settings,
}) async {
  if (job.id == null) return;
  try {
    final content = File(job.sourcePath).readAsStringSync();
    final subtitle = const SrtParser().parse(content);
    const chunker = SubtitleChunker();
    final chunks = chunker.chunk(
      subtitle.cues,
      budgetTokens: settings.maxTokensPerChunk,
    );
    final records = <ChunkRecord>[];
    for (var i = 0; i < chunks.length; i++) {
      records.add(
        ChunkRecord(
          jobId: job.id!,
          index: i,
          startCue: chunks[i].first.index,
          endCue: chunks[i].last.index,
          status: ChunkStatus.pending,
          sourceText: chunks[i].map((c) => '${c.index}: ${c.text}').join('\n'),
        ),
      );
    }
    await jobStore.insertChunks(job.id!, records);
  } catch (_) {
    // Parsing failure: keep the job but no skeleton (it will fail at run time).
  }
}
