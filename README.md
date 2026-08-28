# Subtitle AI Translator

Translate SRT subtitle files using any OpenAI-compatible LLM API (OpenRouter, 9Router, local servers, ...). Runs on Android, Windows, macOS and Linux.

## Features

- Batch translate multiple `.srt` files at once.
- **Resume support**: every chunk is persisted as it is translated; interrupted jobs continue where they left off.
- **Chained memory**: the model carries a rolling memory note across chunks so names and tone stay consistent through the whole file.
- **Glossary**: pin terms to fixed translations (`John = جان`) applied to every chunk.
- **Preview / manual editing**: review and fix any line before exporting.
- **Cost estimate**: token usage per chunk, with configurable per-1M-token rates.

## Supported formats

| Format | Status |
| --- | --- |
| SRT | Full support |
| ASS/SSA, VTT | Planned |

## Requirements

- Any LLM endpoint compatible with the OpenAI `chat/completions` API
  (Base URL + API key + model id).

## Build

### Prerequisites

Install the Flutter SDK (stable channel) for your platform, then:

```sh
flutter pub get
```

### Android

```sh
flutter build apk --release --split-per-abi
```

### Windows

```sh
flutter build windows --release
```

### macOS

```sh
flutter build macos --release
```

### Linux

```sh
flutter build linux --release
```

## Releases

GitHub Actions builds all platforms when a tag matching `v*` is pushed:

```sh
git tag v0.1.0
git push origin v0.1.0
```

Artifacts are attached to the GitHub Release automatically.

## Development

```sh
flutter analyze
flutter test
```

## Privacy

The app calls only the LLM endpoint you configure. Subtitles are processed
locally; per-chunk results and settings are stored on your device
(SQLite + shared preferences). API keys are never shared outside your device.

## License

MIT
