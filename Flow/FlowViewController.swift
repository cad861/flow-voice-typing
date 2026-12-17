//
//  FlowViewController.swift
//  Flow
//

import UIKit
import AVFoundation

class FlowViewController: UIViewController {
    
    @IBOutlet weak var waveformView: WaveformView!
    @IBOutlet weak var recordButton: UIButton!
    
    private var audioEngine: AVAudioEngine?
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
        dismiss(animated: true)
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
        
        // Start audio recording
        audioEngine = AVAudioEngine()
        let tapInterval = AVAudioFrameCount(10)
        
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
            print("Error starting audio session: \(error)")
            isRecording = false
            recordButton.setTitle("Hold to Record", for: .normal)
            recordButton.backgroundColor = .systemBlue
        }
    }
    
    private func stopRecording() {
        guard let engine = audioEngine, let audioURL = audioFileURL else { return }
        
        engine.inputNode.removeTap(engine.inputNode.onBus)
        engine.stop()
        audioEngine = nil
        isRecording = false
        recordButton.setTitle("Hold to Record", for: .normal)
        recordButton.backgroundColor = .systemBlue
        
        // Process the recording
        Task {
            do {
                let text = try await WhisperService.shared.transcribe(audioURL: audioURL)
                DispatchQueue.main.async { [weak self] in
                    self?.presentTranscriptionResult(text)
                }
            } catch {
                print("Transcription error: \(error)")
            }
        }
    }
    
    private func presentTranscriptionResult(_ text: String) {
        let alert = UIAlertController(title: "Transcription", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        alert.addAction(UIAlertAction(title: "Copy", style: .default) { [weak self] _ in
            UIPasteboard.general.string = text
        })
        present(alert, animated: true)
    }
}
