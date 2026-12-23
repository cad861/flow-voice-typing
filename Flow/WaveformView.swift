//
//  WaveformView.swift
//  Flow
//

import UIKit

/// Scrolling bar visualisation of recent microphone levels (0...1).
final class WaveformView: UIView {

    private var levels: [CGFloat] = []
    private let maxBars = 60
    var barColor: UIColor = .systemBlue { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    func add(level: CGFloat) {
        levels.append(max(0, min(1, level)))
        if levels.count > maxBars { levels.removeFirst(levels.count - maxBars) }
        setNeedsDisplay()
    }

    func reset() {
        levels.removeAll()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let slot = rect.width / CGFloat(maxBars)
        let barWidth = max(1, slot * 0.6)
        let midY = rect.midY
        context.setFillColor(barColor.cgColor)

        let start = maxBars - levels.count
        for (index, level) in levels.enumerated() {
            let height = max(2, level * rect.height)
            let x = CGFloat(start + index) * slot + (slot - barWidth) / 2
            let bar = CGRect(x: x, y: midY - height / 2, width: barWidth, height: height)
            context.addPath(UIBezierPath(roundedRect: bar, cornerRadius: barWidth / 2).cgPath)
        }
        context.fillPath()
    }
}
