import AVFoundation

@MainActor
final class SandSound {
    static let shared = SandSound()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private var isWired = false

    func play(seconds: Double) {
        guard let format, let buffer = Self.buffer(seconds: seconds, format: format) else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient)
            if !isWired {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                isWired = true
            }
            if !engine.isRunning { try engine.start() }
        } catch {
            return
        }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.play()
    }

    private static func buffer(seconds: Double, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let length = Int((seconds * rate).rounded(.up))
        guard length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(length)
        let samples = grains(length: length, seconds: seconds, rate: rate)
        var highpass = Biquad()
        var bandpass = Biquad()
        var lowpass = Biquad()
        highpass.tune(.highpass, frequency: 1600, q: 1.122, rate: rate)
        lowpass.tune(.lowpass, frequency: 9000, q: 1.122, rate: rate)
        for index in 0..<length {
            let time = Double(index) / rate
            if index % 64 == 0 {
                bandpass.tune(.bandpass, frequency: 5200 * (1 + 0.25 * time / seconds), q: 0.35, rate: rate)
            }
            let filtered = lowpass.process(bandpass.process(highpass.process(samples[index])))
            channel[index] = Float(filtered * envelope(at: time, seconds: seconds))
        }
        return buffer
    }

    private static func grains(length: Int, seconds: Double, rate: Double) -> [Double] {
        var samples = (0..<length).map { _ in Double.random(in: -1...1) * 0.24 }
        for _ in 0..<Int((360 * seconds).rounded()) {
            let start = Int.random(in: 0..<length)
            let span = Int(Double.random(in: 0.0008...0.0035) * rate)
            let loudness = 0.45 * pow(Double.random(in: 0...1), 3)
            for offset in 0..<max(0, min(span, length - start)) {
                let shape = sin(.pi * Double(offset) / Double(span))
                samples[start + offset] += Double.random(in: -1...1) * loudness * shape
            }
        }
        return samples
    }

    private static func envelope(at time: Double, seconds: Double) -> Double {
        let volume = 0.1
        let attack = 0.2
        let releaseStart = max(attack, seconds - 0.75)
        if time < attack { return volume * time / attack }
        if time < releaseStart { return volume }
        let progress = (time - releaseStart) / max(seconds - releaseStart, 0.001)
        return volume * pow(0.0001 / volume, min(1, progress))
    }
}

private struct Biquad {
    enum Kind { case lowpass, highpass, bandpass }

    private var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    mutating func tune(_ kind: Kind, frequency: Double, q: Double, rate: Double) {
        let omega = 2 * Double.pi * frequency / rate
        let alpha = sin(omega) / (2 * q)
        let cosine = cos(omega)
        let a0 = 1 + alpha
        switch kind {
        case .lowpass:
            (b0, b1, b2) = ((1 - cosine) / 2 / a0, (1 - cosine) / a0, (1 - cosine) / 2 / a0)
        case .highpass:
            (b0, b1, b2) = ((1 + cosine) / 2 / a0, -(1 + cosine) / a0, (1 + cosine) / 2 / a0)
        case .bandpass:
            (b0, b1, b2) = (alpha / a0, 0, -alpha / a0)
        }
        (a1, a2) = (-2 * cosine / a0, (1 - alpha) / a0)
    }

    mutating func process(_ input: Double) -> Double {
        let output = b0 * input + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        (x2, x1) = (x1, input)
        (y2, y1) = (y1, output)
        return output
    }
}
