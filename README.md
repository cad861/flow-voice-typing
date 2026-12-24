# Flow

Wispr Flow–style voice typing for iOS. Talk in any app with the Flow keyboard. WhisperAI transcribes the speech, Claude cleans it up, and the keyboard types it in.

## How it works

iOS never lets a custom keyboard use the microphone, so Flow works the same way Wispr Flow does on iOS:

1. In any text field, switch to the **Flow** keyboard and tap the mic.
2. The first time, the Flow app opens, starts a **Flow session** and begins listening. Swipe back to your app and keep talking.
3. Tap the mic again to finish. The app sends the audio to **WhisperAI**, removes fillers and false starts with **Claude**, and the keyboard types the result into the field.
4. While the session is live (5 minutes after your last dictation), the mic works straight from the keyboard without opening the app.

The app can also dictate on its own screen. Each result is copied to the clipboard as well.

## Setup

1. Open `Flow.xcodeproj`. For both targets (Flow and FlowKeyboard), go to **Signing & Capabilities** and choose your Team. The App Group `group.com.flowapp.Flow` is registered automatically.
2. API keys (choose one):
   - **In the app:** tap **API Keys** and paste your WhisperAI key (`wai_…`) and, optionally, your Anthropic key. They are stored in the iPhone's Keychain.
   - **For testing builds:** copy `Flow/Secrets.example.xcconfig` to `Flow/Secrets.xcconfig` and fill it in. That file is gitignored, and its keys are only included in Debug builds (Run from Xcode), never Release/TestFlight. **Never commit keys, because this repo is public.**
3. Build and run on a real iPhone.
4. On the iPhone: Settings › General › Keyboard › Keyboards › Add New Keyboard › **Flow**, then tap it and turn on **Allow Full Access**.

## Layout

- `Flow/`: the app. `DictationEngine` (session and recording), `WhisperService` (WhisperAI), `CleanupService` (Claude), `APIKeys`/`KeychainHelper`, and the UI.
- `FlowKeyboard/`: the keyboard extension, with the mic button plus globe, space, delete and return keys.
- `Shared/SharedStore.swift`: App Group state and Darwin notifications shared by both targets.
