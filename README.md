# Flow

A voice-to-text transcription app for iOS that uses Whisper and Claude for speech recognition.

## Features

- Real-time waveform visualization
- Hold-to-record functionality
- Transcription using OpenAI Whisper API
- Transcription using Anthropic Claude API
- Copy transcription to clipboard
- Clean, minimal UI

## Setup

1. Open the project in Xcode
2. Update the API keys in `WhisperService.swift` and `ClaudeService.swift`:
   - Replace `your-api-key-here` with your OpenAI API key
   - Replace `your-api-key-here` with your Anthropic API key
3. Update the bundle identifier to match your team
4. Build and run on a physical device (required for microphone access)

## Project Structure

- `Flow/` - Main app
  - `FlowViewController.swift` - Main view controller
  - `WaveformView.swift` - Waveform visualization
  - `WhisperService.swift` - OpenAI Whisper API integration
  - `ClaudeService.swift` - Anthropic Claude API integration
- `FlowKeyboard/` - Keyboard extension
  - `FlowKeyboardViewController.swift` - Keyboard view controller
  - `WaveformView.swift` - Waveform visualization
  - `WhisperService.swift` - OpenAI Whisper API integration
  - `ClaudeService.swift` - Anthropic Claude API integration

## Requirements

- iOS 15.0+
- Xcode 15.0+
- Physical device (simulator does not support microphone)

## License

MIT
