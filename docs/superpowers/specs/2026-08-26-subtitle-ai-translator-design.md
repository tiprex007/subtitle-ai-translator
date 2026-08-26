# Subtitle AI Translator — Design Document

- **Date:** 2026-08-26
- **Status:** Approved
- **Platform:** Flutter (Android + Windows + macOS + Linux)

## 1. Overview

A cross-platform desktop/mobile GUI application that translates subtitle files
using LLM APIs (OpenAI-compatible, e.g. OpenRouter / 9Router). The app lets the
user supply a host URL and API key, pick a model, and translate one or many
subtitle files in a batch. Files are chunked to fit small-context models, and
chunks are processed in a chain that carries a compact "memory" forward so names,
terms, and tone stay consistent across the whole file.

## 2. Goals / Non-Goals

### Goals

- Translate SRT subtitle files reliably, preserving original timings.
- Work with OpenAI-compatible chat-completions endpoints and multiple models
  behind a single API key.
- Chunk large files to stay within a model's context window; support
  small-context models.
- Chained translation with memory for consistency across chunks.
- User glossary to lock names/terms across all chunks.
- Batch processing of multiple files.
- Resume: every chunk is persisted immediately; interrupted jobs continue.
- Preview/edit UI: original + translation side by side with manual editing.
- Approximate token usage and cost report per file.
- Installers for Windows, macOS, Linux and an APK for Android via GitHub Actions.

### Non-Goals (future / staged)

- ASS/SSA and VTT formats (parse-and-translate) — staged after SRT is solid.
- Model-quality comparison / routing (only a model picker for now).
- On-device (offline) translation.

## 3. Architecture

Single Flutter codebase. Layered so each part is independently testable.

```
lib/
├── main.dart
├── app.dart                        # MaterialApp, theming, routing
├── models/
│   ├── subtitle.dart               # SubtitleCue, Subtitle, SubtitleFormat
│   ├── app_settings.dart           # API settings, model, language, token budget
│   ├── glossary.dart               # GlossaryEntry, Glossary
│   ├── job.dart                    # TranslationJob, JobStatus, ChunkResult
│   └── report.dart                 # TokenUsage, CostReport
├── services/
│   ├── subtitle_parser/
│   │   ├── subtitle_parser.dart    # interface
│   │   └── srt_parser.dart
│   ├── chunker/
│   │   └── subtitle_chunker.dart   # token-aware chunking
│   ├── llm/
│   │   ├── llm_client.dart         # interface
│   │   └── openai_compatible_client.dart
│   ├── pipeline/
│   │   ├── translation_pipeline.dart
│   │   └── prompts.dart            # prompt builders
│   ├── glossary/
│   │   └── glossary_store.dart
│   ├── storage/
│   │   ├── settings_store.dart     # shared_preferences
│   │   ├── job_store.dart          # sqflite (sqlite3 on desktop)
│   │   └── app_database.dart
│   └── batch/
│       └── batch_queue.dart
├── ui/
│   ├── screens/
│   │   ├── home_screen.dart
│   │   ├── settings_screen.dart
│   │   ├── queue_screen.dart
│   │   ├── preview_screen.dart
│   │   └── report_screen.dart
│   └── widgets/
│       ├── model_picker.dart
│       ├── glossary_editor.dart
│       └── job_tile.dart
└── tests/
```

## 4. Core Components

### 4.1 Subtitle Model & SRT Parser

- `SubtitleCue { int index; Duration start; Duration end; String text; String? translation; }`
- `Subtitle { List<SubtitleCue> cues; }`
- `SrtParser.parse(String content) -> Subtitle`
  - Handles: BOM, CRLF/LF, blank-line separation, 3-digit/2-digit millisecond
    precision, cue index, timestamps `HH:MM:SS,mmm --> HH:MM:SS,mmm`, multi-line
    text, HTML tags stripping for translation (kept for output if present).
  - Strict mode off: tolerant to missing blank lines between cues.
- `SrtWriter.build(Subtitle, {bool withTranslations}) -> String`
  - Preserves original cue indices and timestamps exactly; translation replaces
    text; restores stripped tags only for the original (untranslated) side.

### 4.2 Chunker

- Budget-based: `maxTokensPerChunk` config (default ~1000, min 200).
- Token estimate heuristic: `tokens ~= text.length / 4` for latin, refined per
  character class; safe over-estimate so we never exceed the model window.
- `chunkCues(cues, budget, tokenEstimator) -> List<List<SubtitleCue>>`
  - Greedy fill; never split a single cue mid-text.
  - If a single cue exceeds the budget, it is processed alone (and the pipeline
    can shrink further / fall back).
- Serialization safety: prompt text is JSON-escaped by the HTTP client.

### 4.3 LLM Client

`LlmClient` interface:

```dart
class ChatMessage { final String role; final String content; }
class ChatResponse { final String content; final int? promptTokens; final int? completionTokens; final String model; }
abstract class LlmClient {
  Future<List<String>> listModels();
  Future<ChatResponse> chat({required List<ChatMessage> messages, double temperature = 0.3});
}
```

`OpenAiCompatibleClient`:

- Base URL + `/chat/completions`, `/models`.
- Custom `Authorization: Bearer <key>` header (and optional custom header name).
- Retry with exponential backoff on 429/5xx; honors `Retry-After`.
- `temperature` from settings; `max_tokens` capped to model budget.
- Reports `prompt_tokens`, `completion_tokens` from response (when present) for
  the approximate usage report; falls back to heuristic estimation otherwise.

### 4.4 Translation Pipeline (chained with memory)

Per file:

1. Parse SRT → `Subtitle`.
2. Chunk cues with the configured token budget.
3. For each chunk in order:
   - Build system prompt: role (professional subtitle translator), target
     language, glossary (term → fixed translation), memory summary from
     previous chunks.
   - User prompt: the numbered source lines (index: text).
   - Request translation; parse the numbered response; on missing entries,
     keep source text and flag the chunk as needing attention.
   - Update memory: ask the model (or derive heuristically) for a compact
     memory note of key names/terms/style decisions.
   - Persist chunk results immediately (resume).
4. Assemble translations into the `Subtitle`, preserving order.
5. Compute usage/cost report.

- **Memory** object: bounded (e.g. last 2000 chars) so it never blows the
  context for small models.
- **Glossary injection**: always at the top of the system prompt.
- **Retry/fallback**: if a chunk errors (rate limit, timeout, network) the chunk
  is marked `failed`, persisted, and the queue moves on or retries per settings;
  on resume the failed/pending chunks are re-attempted.

### 4.5 Storage & Resume

- `SettingsStore` via `shared_preferences` (json blob for structured settings).
- `JobStore` via `sqflite`/`sqlite3`:
  - `jobs(id, title, source_path, format, status, settings_json, created_at)`
  - `chunks(job_id, index, start_cue, end_cue, status, source_text, translation, memory_note, usage_json, updated_at)`
- On app start, `home_screen` lists saved jobs with status; tapping resumes.

### 4.6 Batch Queue

- Add files → creates one `Job` per file → processes sequentially (configurable
  maxConcurrent = 1 default).
- Per-job state machine: pending → running → done | failed | paused.
- Cancellation: current chunk finishes; remaining chunks stay pending.
- Progress reporting via a `ValueNotifier<JobProgress>`.

### 4.7 Usage & Cost Report

- Collect `prompt_tokens` / `completion_tokens` per chunk from API responses.
- Approximate fallback estimator when the API omits usage.
- Cost: `cost = (prompt_tokens/1e6 * prompt_rate) + (completion_tokens/1e6 * completion_rate)`
  with optional per-model rates in settings (editable); shows "approx" label.

## 5. UI Screens

| Screen | Purpose |
|--------|---------|
| Home | Pick files (or drop), choose output dir, list saved jobs with resume |
| Settings | Host URL, API key (obscured, stored locally), model picker (fetched from `/models`), source/target language, max tokens, temperature, retries, cost rates, glossary editor |
| Queue | Running jobs, per-chunk progress, pause/cancel |
| Preview | Side-by-side original/translation list, editable translation cells, save output |
| Report | Per-file token usage + approx cost |

## 6. Error Handling & Robustness

- **429 / 5xx**: backoff retry (default 3 attempts), honor `Retry-After`.
- **Network**: chunk marked failed, persisted; resume re-attempts.
- **Context overflow**: on repeated failure with a too-large chunk, shrink budget
  for that chunk and re-chunk.
- **Parse errors**: strict parsing fails fast with a friendly message; tolerant
  fallback parses what it can and reports warnings.
- **No data loss**: results are persisted per chunk before moving on.

## 7. Testing Strategy

- Unit: `srt_parser_test.dart` (BOM, CRLF, precision, multiline, malformed),
  `subtitle_chunker_test.dart` (budget boundaries, single-cue overflow),
  `prompts_test.dart`, `usage_report_test.dart`.
- LLM client: mock HTTP server (`package:http` MockClient) verifying request
  shape, auth header, retries on 429, usage parsing.
- Pipeline: fake `LlmClient` to assert memory chaining and glossary injection.
- Run: `flutter analyze` + `flutter test`.

## 8. Distribution / CI

GitHub Actions matrix (`.github/workflows/release.yml`):

- Windows: `flutter build windows` → zip / NSIS msi.
- macOS: `flutter build macos` → dmg.
- Linux: `flutter build linux` → AppImage.
- Android: `flutter build apk --release` → apk.
- Trigger: tag `v*` + manual `workflow_dispatch`.

## 9. Security Notes

- API key stored locally only (shared_preferences), never logged or committed.
- All requests over HTTPS; no key in URL.
- README warns about API key confidentiality.

## 10. Open Questions / Risks

- sqflite on desktop requires `sqflite_common_ffi`; ensure correct setup.
- File picker on desktop uses `file_picker` or `file_selector`; `file_selector`
  is officially supported cross-platform.
- Persisting sqlite DB path differs per platform — use `path_provider`.
