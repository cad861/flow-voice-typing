//
//  FlowKeyboardViewController.swift
//  FlowKeyboard
//

import UIKit
import AVFoundation

class FlowKeyboardViewController: UIViewController {
    
    @IBOutlet weak var waveformView: WaveformView!
    @IBOutlet weak var recordButton: UIButton!
    
    private var audioEngine: AVAudioEngine?
    private var audioRecorder: AVAudioRecorder?
    private var isRecording = false
    private var audioFileURL: URL?
    private var tempDirectory: URL?
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    private func setupUI() {
        title = "Flow"
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(doneTapped))
    }
    
    @objc private func doneTapped() {
        textDocumentProxy?.insertText(" ")
        resignFirstResponder()
    }
    
    @IBAction func recordButtonTapped(_ sender: UIButton) {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    private func startRecording() {
        isRecording = true
        recordButton.setTitle("Release to Stop", for: .normal)
        recordButton.backgroundColor = .systemRed
        
        // Create temp directory for recording
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FlowRecordings")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        tempDirectory = tempDir
        audioFileURL = tempDir.appendingPathComponent("recording_\(UUID().uuidString).wav")
        
        // Configure audio session
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Error setting up audio session: \(error)")
            isRecording = false
            recordButton.setTitle("Hold to Record", for: .normal)
            recordButton.backgroundColor = .systemBlue
            return
        }
        
        // Start recording to file
        let recordingSettings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false
        ]
        
        do {
            audioRecorder = try AVAudioRecorder(url: audioFileURL!, settings: recordingSettings)
            audioRecorder?.isMeteringEnabled = true
            audioRecorder?.record()
            
            // Start waveform visualization
            setupWaveformVisualization()
            
        } catch {
            print("Error starting recording: \(error)")
            isRecording = false
            recordButton.setTitle("Hold to Record", for: .normal)
            recordButton.backgroundColor = .systemBlue
        }
    }
    
    private func setupWaveformVisualization() {
        let tapInterval = AVAudioFrameCount(10)
        
        audioEngine = AVAudioEngine()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true)
            
            audioEngine!.inputNode.installTap(onBus: 0, bufferSize: tapInterval, format: nil) { [weak self] buffer, time in
                guard let self = self else { return }
                
                let channelData = buffer.floatChannelData![0]
                let channelDataCount = Int(buffer.frameLength)
                var maxVal: Float = 0.0
                
                for i in 0..<channelDataCount {
                    let val = abs(channelData[i])
                    if val > maxVal { maxVal = val }
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.waveformView.peaks.append(maxVal)
                    self?.waveformView.peaks.removeFirst()
                    self?.waveformView.setNeedsDisplay()
                }
            }
            
            audioEngine!.prepare()
            try audioEngine!.start()
            
        } catch {
            print("Error starting audio engine: \(error)")
        }
    }
    
    private func stopRecording() {
        // Stop waveform visualization
        if let engine = audioEngine {
            engine.inputNode.removeTap(engine.inputNode.onBus)
            engine.stop()
            audioEngine = nil
        }
        
        // Stop file recording
        audioRecorder?.stop()
        audioRecorder = nil
        
        isRecording = false
        recordButton.setTitle("Hold to Record", for: .normal)
        recordButton.backgroundColor = .systemBlue
        
        // Process the recording
        Task {
            do {
                let text = try await WhisperService.shared.transcribe(audioURL: audioFileURL!)
                DispatchQueue.main.async { [weak self] in
                    self?.insertTranscription(text)
                }
            } catch {
                print("Transcription error: \(error)")
            }
        }
    }
    
    private func insertTranscription(_ text: String) {
        textDocumentProxy?.insertText(text)
    }
    
    private func deleteBackward() {
        textDocumentProxy?.deleteBackward()
    }
    
    // MARK: - UIResponder Overrides
    
    override func resignFirstResponder() {
        super.resignFirstResponder()
        if isRecording {
            stopRecording()
        }
    }
}
