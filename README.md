# ParaVoice

Local macOS menu bar dictation powered by NVIDIA Parakeet via FluidAudio.

ParaVoice runs speech recognition locally on Apple Silicon, then pastes the transcription into the active app with a push-to-talk hotkey.

## Features

- Native SwiftUI menu bar app with no Dock icon via accessory activation policy
- Hold Right Command to start recording, release to stop and transcribe
- Audio capture via `AVAudioEngine`
- System-wide text injection using clipboard paste for browser/app compatibility
- Local transcription history stored in SQLite at `~/Library/Application Support/ParaVoice/history.sqlite`
- Settings window for permissions and injection behavior
- Local diagnostic log at `~/Library/Application Support/ParaVoice/ParaVoice.log`

## Requirements

- macOS 14 or later
- Apple Silicon Mac
- Xcode 26 or compatible Swift 6 toolchain
- Network access on first run to download the FluidAudio Parakeet v2 CoreML model

## Develop

```bash
./scripts/build-app.sh
open build/ParaVoice.app
```

Do not use `swift run` for normal testing. It launches ParaVoice as a terminal process instead of a real `.app`, which makes menu bar behavior and macOS Privacy settings unreliable.

## Package A Release

```bash
./scripts/package-release.sh
```

This creates:

- `dist/ParaVoice.app`
- `dist/ParaVoice.zip`

To install locally:

```bash
./scripts/install-app.sh
```

This installs `/Applications/ParaVoice.app`.

## First-Run Setup

1. Launch `build/ParaVoice.app` or `/Applications/ParaVoice.app`
2. In System Settings > Privacy & Security > Microphone, enable ParaVoice
3. In System Settings > Privacy & Security > Accessibility, enable ParaVoice
4. Hold Right Command, dictate, then release to transcribe and paste
5. If the first run is slow, wait for the model download to finish and try again

If paste stops working after rebuilding or reinstalling the app, remove the old ParaVoice entry from Accessibility and add the current `.app` bundle again. Ad-hoc signing can cause macOS to treat a rebuilt app as a new binary.

## Privacy

Audio is captured in memory and sent to FluidAudio/Parakeet locally for transcription. ParaVoice does not include telemetry or analytics. The first-run model download is handled by FluidAudio and stores model files in its local model cache.
