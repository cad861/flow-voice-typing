# Flow

Voice typing for iOS: record in the Flow app, transcribe with OpenAI Whisper, insert anywhere with the Flow keyboard.

## How it works

iOS does not let custom keyboards use the microphone, so:

1. In the Flow keyboard, tap **Record**. It opens the Flow app (`flowvoice://record`) and starts recording.
2. Tap **Stop**. The app transcribes with Whisper, saves the text to the shared App Group (`group.com.flowapp.Flow`), and copies it to the clipboard.
3. Switch back to your app and tap **Insert** on the Flow keyboard.

## Setup

1. Open `Flow.xcodeproj`. For **both** targets (Flow, FlowKeyboard), go to Signing & Capabilities and pick your Team. Automatic signing registers the App Group.
2. Run on your iPhone. In the app, tap **API Key** and paste your OpenAI key (stored in the Keychain).
3. Settings › General › Keyboard › Keyboards › Add New Keyboard › Flow, then turn on **Allow Full Access** (needed to read the shared App Group).

## Structure

- `Flow/` - app: recording, Whisper, Keychain, waveform
- `FlowKeyboard/` - keyboard extension (`UIInputViewController`, no mic)
- `Shared/SharedStore.swift` - App Group storage, compiled into both targets
