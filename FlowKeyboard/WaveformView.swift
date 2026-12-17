//
//  WaveformView.swift
//  FlowKeyboard
//

import UIKit
import AVFoundation

class WaveformView: UIView {
    
    private var audioEngine: AVAudioEngine?
    private var tapMeasurement: AVAudioNodeTapMeasurement?
    private var isRecording = false
    private var peaks: [Float] = Array(repeating: 0.0, count: 100)
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }
    
    private func setupView() {
        backgroundColor = .clear
    }
    
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        
        ctx.clear(rect)
        
        let barWidth = rect.width / CGFloat(peaks.count)
        
        for (i, peak) in peaks.enumerated() {
            let x = CGFloat(i) * barWidth
            let barHeight = rect.height * peak
            let y = rect.height - barHeight
            
            ctx.setFillColor(UIColor.systemBlue.withAlphaComponent(0.6).cgColor)
            ctx.fill(CGRect(x: x, y: y, width: barWidth - 1, height: barHeight))
        }
    }
    
    func reset() {
        peaks = Array(repeating: 0.0, count: 100)
        setNeedsDisplay()
    }
}
