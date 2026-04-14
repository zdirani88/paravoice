# ParaVoice

Local macOS menu bar dictation and capture powered by NVIDIA Parakeet via FluidAudio.

ParaVoice runs speech recognition locally on Apple Silicon. Normal dictation pastes into the active app with a push-to-talk hotkey, and capture mode sends structured notes to a Google Sheet through a Google Apps Script web app.

## Features

- Native SwiftUI menu bar app with no Dock icon via accessory activation policy
- Hold Right Command to start recording, release to stop and transcribe
- Hold Right Option to start capture mode, release to transcribe and send to Google Sheets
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
5. To enable capture mode, configure a Google Apps Script web app URL in Settings
6. Hold Right Option, speak, then release to send a structured capture
7. If the first run is slow, wait for the model download to finish and try again

If paste stops working after rebuilding or reinstalling the app, remove the old ParaVoice entry from Accessibility and add the current `.app` bundle again. Ad-hoc signing can cause macOS to treat a rebuilt app as a new binary.

## Google Sheets Capture Setup

1. Create a Google Sheet with headers in row 1:

```text
timestamp | text | type | source | metadata
```

2. In the sheet, open `Extensions > Apps Script`
3. Replace the script contents with:

```javascript
function doPost(e) {
  const sheet = SpreadsheetApp.getActiveSpreadsheet().getSheets()[0];
  const payload = JSON.parse(e.postData.contents || "{}");

  sheet.appendRow([
    payload.capturedAtDisplay || payload.capturedAtISO8601 || "",
    payload.text || "",
    payload.type || "capture",
    payload.source || "desktop",
    payload.metadataJSON || ""
  ]);

  return ContentService
    .createTextOutput(JSON.stringify({ ok: true }))
    .setMimeType(ContentService.MimeType.JSON);
}
```

4. Click `Deploy > New deployment`
5. Choose type `Web app`
6. Set:
   - Execute as: `Me`
   - Who has access: `Anyone`
7. Click `Deploy` and copy the web app URL
8. Open ParaVoice Settings and paste that URL into `Apps Script web app URL`
9. Keep `Enable capture mode` turned on

ParaVoice will `POST` JSON to that endpoint and the script will append one row per capture.

## Privacy

Audio is captured in memory and sent to FluidAudio/Parakeet locally for transcription. ParaVoice does not include telemetry or analytics. The first-run model download is handled by FluidAudio and stores model files in its local model cache.
