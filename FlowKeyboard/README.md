# FlowKeyboard

FlowKeyboard is a custom keyboard extension for iOS that lets you record audio and transcribe it using Whisper AI.

## Features

- Real-time waveform visualization during recording
- Hold-to-record interface
- Transcription using Whisper AI
- Clean, minimal UI

## Setup

1. Open the project in Xcode
2. Update the API key in `WhisperService.swift` with your OpenAI API key
3. Update the bundle identifier to your own
4. Connect your iPhone and run the app

## Usage

1. Open the app
2. Hold the record button to start recording
3. Release to stop and transcribe
4. The transcribed text will be inserted into the keyboard

## Requirements

- iOS 17.0+
- Xcode 15.0+
- OpenAI API key

## License

MIT
