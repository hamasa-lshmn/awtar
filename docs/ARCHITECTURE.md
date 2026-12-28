# Awtar Architecture

## Layer Overview

Dependencies flow downward and are enforced in CI by [`flutter_app/tools/check_arch.dart`](../flutter_app/tools/check_arch.dart) (max 500 lines per file under `flutter_app/lib/`).

```mermaid
flowchart TD
  UI["lib/screens + lib/widgets (Modular UI Screens, Painters, Sheets)"]
  APP["lib/application (Riverpod Providers & SongController)"]
  INFRA["lib/audio + lib/storage + lib/analysis/analysis_service.dart"]
  DOMAIN["lib/theory + lib/analysis/stages + lib/tab + lib/models (Pure Dart)"]
  UI --> APP
  UI --> INFRA
  UI --> DOMAIN
  APP --> INFRA
  APP --> DOMAIN
  INFRA --> DOMAIN
```

| Layer | Path | Responsibilities |
|---|---|---|
| **Domain / DSP (Pure Dart)** | `lib/theory/`, `lib/tab/`, `lib/analysis/stages/` | Music theory (keys, scales, chord voicings, regridding), MusicXML/MIDI tab conversion, and modular DSP stages (`fft.dart`, `wav_decoder.dart`, `models.dart`, `chroma_stage.dart`, `rhythm_stage.dart`, `tempo_stage.dart`, `chord_stage.dart`, `bar_stage.dart`, `key_section_stage.dart`). Zero Flutter / `dart:ui` imports. |
| **Application (Riverpod)** | `lib/application/` | `providers.dart` (`audioOutputFactoryProvider`, `analysisServiceProvider`, `songControllerProvider`) and `SongController` (`SongViewState`: key overrides, chord corrections, bar regridding, capo suggestion). |
| **Platform / Infrastructure** | `lib/audio/`, `lib/storage/`, `lib/analysis/analysis_service.dart` | `AudioOutput` interface (`AudioPlayersOutput` default), `AnalysisService` interface (`IsolateAnalysisService` / `SyncAnalysisService`), Karplus-Strong synthesis, local song/key/correction persistence. |
| **UI & L10n** | `lib/screens/`, `lib/widgets/`, `lib/l10n/` | Modular screen files (each ≤ 500 lines) with extracted sub-views/painters (`screens/song/`, `screens/ear/`, `screens/reference/`, `screens/analyse/`, `screens/band/`) and split Arabic/English string modules. |

## Architecture Decision Records (ADRs)

### ADR-01: Modular DSP Pipeline Stages
- **Context:** `lib/analysis/pipeline.dart` had grown to 2,387 lines mixing FFT, WAV decoding, onset/tempo tracking, chroma extraction, HMM chord decoding, bar gridding, and section detection.
- **Decision:** Split the pipeline into focused modules under `lib/analysis/stages/` (`fft.dart`, `wav_decoder.dart`, `models.dart`, `chroma_stage.dart`, `rhythm_stage.dart`, `tempo_stage.dart`, `chord_stage.dart`, `bar_stage.dart`, `key_section_stage.dart`), keeping `pipeline.dart` as the orchestrator + tuning facade while preserving bit-exact output verified by `tools/make_demo_analysis.dart --check`.

### ADR-02: Injectable `AudioOutput` & `AnalysisService` Interfaces
- **Context:** Direct coupling to `audioplayers` and `Isolate.run` prevented deterministic unit testing of `NoteSequencePlayer` without mocking platform channels.
- **Decision:** Introduce `AudioOutput` (`lib/audio/audio_output.dart`) and `AnalysisService` (`lib/analysis/analysis_service.dart`), wired via Riverpod providers in `lib/application/providers.dart`.

### ADR-03: Automated 500-Line & Layer Boundary Gate
- **Context:** Screens (`song_screen.dart` at 2,695 lines, `ear_screen.dart` at 997 lines) and `l10n/strings.dart` (1,808 lines) had become monolithic.
- **Decision:** Break every screen and localization file into ≤ 500-line modules and enforce both the 500-line cap and pure-domain boundary in CI via `dart tools/check_arch.dart`.
