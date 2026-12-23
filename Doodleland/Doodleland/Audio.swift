import AVFoundation

// Procedural sound. No bundled audio assets:
// every SFX and the gentle music loop are synthesized from oscillators at runtime.

enum SFX: CaseIterable { case tap, tool, color, pop, open, save, erase, win }

final class Sound {
    static let shared = Sound()

    private let engine = AVAudioEngine()
    private var sfxNodes: [AVAudioPlayerNode] = []
    private var sfxIndex = 0
    private let musicNode = AVAudioPlayerNode()
    private let sampleRate = 44_100.0
    private let format: AVAudioFormat
    private var graphBuilt = false
    private var musicBuffer: AVAudioPCMBuffer?
    private var sfxCache: [SFX: AVAudioPCMBuffer] = [:]

    private(set) var muted = false
    private(set) var musicOn = false

    private enum Wave { case sine, triangle }
    private struct Note { var freq: Double; var start: Double; var dur: Double; var type: Wave; var peak: Double; var glide: Double? = nil }

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        for _ in 0..<8 { sfxNodes.append(AVAudioPlayerNode()) }
    }

    func startIfNeeded() {
        buildGraphIfNeeded()
        startEngine()
    }

    // Build the audio graph exactly once (idempotent), then (re)start the engine.
    private func buildGraphIfNeeded() {
        guard !graphBuilt else { return }
        graphBuilt = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [])
        for n in sfxNodes { engine.attach(n); engine.connect(n, to: engine.mainMixerNode, format: format) }
        engine.attach(musicNode); engine.connect(musicNode, to: engine.mainMixerNode, format: format)
        for s in SFX.allCases { sfxCache[s] = render(notes(for: s)) }   // pre-render once, off the hot path
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                               object: session, queue: .main) { [weak self] note in
            self?.onInterruption(note)
        }
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                               object: engine, queue: .main) { [weak self] _ in
            self?.restart()
        }
    }

    private func startEngine() {
        try? AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning {
            engine.prepare()
            do { try engine.start() } catch { return }
        }
        for n in sfxNodes { n.play() }
        musicNode.play()
    }

    /// Re-arm audio after an interruption, route change, or returning from background.
    func restart() {
        buildGraphIfNeeded()
        startEngine()
        if musicOn { setMusic(true) }
    }
    func foregrounded() { restart() }

    private func onInterruption(_ note: Notification) {
        guard let info = note.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .ended {
            let opts = (info[AVAudioSessionInterruptionOptionKey] as? UInt)
                .map { AVAudioSession.InterruptionOptions(rawValue: $0) } ?? []
            if opts.contains(.shouldResume) { restart() }
        }
    }

    func play(_ sfx: SFX) {
        guard !muted else { return }
        startIfNeeded()
        guard engine.isRunning else { return }
        let buf = sfxCache[sfx] ?? render(notes(for: sfx))
        let node = sfxNodes[sfxIndex]
        sfxIndex = (sfxIndex + 1) % sfxNodes.count
        node.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
    }

    func setMuted(_ m: Bool) {
        muted = m
        musicNode.volume = (m || !musicOn) ? 0 : 0.14
    }

    func setMusic(_ on: Bool) {
        musicOn = on
        startIfNeeded()
        guard engine.isRunning else { return }
        if on {
            if musicBuffer == nil { musicBuffer = renderMusicLoop() }
            musicNode.stop()
            musicNode.volume = muted ? 0 : 0.14
            if let b = musicBuffer {
                musicNode.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
            }
            musicNode.play()
        } else {
            musicNode.stop()
        }
    }

    // MARK: - synthesis

    private func notes(for sfx: SFX) -> [Note] {
        switch sfx {
        case .tap:
            return [Note(freq: 660, start: 0, dur: 0.07, type: .sine, peak: 0.22)]
        case .tool:
            return [Note(freq: 523, start: 0, dur: 0.08, type: .triangle, peak: 0.26),
                    Note(freq: 784, start: 0.05, dur: 0.10, type: .triangle, peak: 0.24)]
        case .color:
            return [Note(freq: 880, start: 0, dur: 0.08, type: .sine, peak: 0.24, glide: 1175)]
        case .pop:
            return [Note(freq: 420, start: 0, dur: 0.12, type: .sine, peak: 0.30, glide: 760)]
        case .open:
            return [Note(freq: 392, start: 0, dur: 0.10, type: .triangle, peak: 0.22, glide: 659),
                    Note(freq: 659, start: 0.08, dur: 0.14, type: .triangle, peak: 0.20)]
        case .save:
            return [523.0, 659.0, 784.0].enumerated().map {
                Note(freq: $0.element, start: Double($0.offset) * 0.07, dur: 0.16, type: .triangle, peak: 0.24)
            }
        case .erase:
            return [Note(freq: 300, start: 0, dur: 0.10, type: .sine, peak: 0.16, glide: 200)]
        case .win:
            var ns: [Note] = []
            let melody = [523.0, 659.0, 784.0, 1047.0, 1319.0]
            for (i, f) in melody.enumerated() {
                ns.append(Note(freq: f, start: Double(i) * 0.12, dur: 0.5, type: .triangle, peak: 0.24))
                ns.append(Note(freq: f * 2, start: Double(i) * 0.12, dur: 0.4, type: .sine, peak: 0.10))
            }
            for i in 0..<6 {
                ns.append(Note(freq: 1568 + Double(i) * 120, start: 0.6 + Double(i) * 0.05, dur: 0.2, type: .sine, peak: 0.08))
            }
            return ns
        }
    }

    private func render(_ notes: [Note], tail: Double = 0.12) -> AVAudioPCMBuffer {
        let total = (notes.map { $0.start + $0.dur }.max() ?? 0.1) + tail
        let frames = AVAudioFrameCount(max(1, total * sampleRate))
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buf.frameLength = frames
        let p = buf.floatChannelData![0]
        for i in 0..<Int(frames) { p[i] = 0 }
        for n in notes { add(n, into: p, frames: Int(frames)) }
        for i in 0..<Int(frames) { p[i] = max(-1, min(1, p[i])) }
        return buf
    }

    private func add(_ n: Note, into p: UnsafeMutablePointer<Float>, frames: Int) {
        let startI = Int(n.start * sampleRate)
        let durI = Int(n.dur * sampleRate)
        guard durI > 0 else { return }
        let atk = min(0.02, n.dur * 0.3)
        var phase = 0.0
        for k in 0..<durI {
            let idx = startI + k
            if idx < 0 || idx >= frames { continue }
            let t = Double(k) / sampleRate
            let f = n.glide.map { n.freq * pow($0 / n.freq, t / n.dur) } ?? n.freq
            phase += 2 * Double.pi * f / sampleRate
            let s: Double = (n.type == .sine) ? sin(phase) : (2 / Double.pi) * asin(sin(phase))
            let env: Double
            if t < atk { env = t / max(atk, 1e-6) }
            else { env = exp(-3.5 * (t - atk) / max(n.dur - atk, 1e-6)) }
            p[idx] += Float(s * n.peak * env)
        }
    }

    // Gentle I–vi–IV–V loop in C (C / Am / F / G): soft triangle pad + sine bass
    // + light pentatonic pluck. ~96 BPM, low volume. Rendered once and looped.
    private func renderMusicLoop() -> AVAudioPCMBuffer {
        let N: [String: Double] = [
            "C3": 130.81, "E3": 164.81, "F3": 174.61, "G3": 196, "A3": 220,
            "C4": 261.63, "D4": 293.66, "E4": 329.63, "G4": 392, "A4": 440,
            "C5": 523.25, "D5": 587.33, "E5": 659.25,
        ]
        let chords: [(bass: Double, pad: [Double])] = [
            (N["C3"]!, [N["C4"]!, N["E4"]!, N["G4"]!]),
            (N["A3"]!, [N["A3"]!, N["C4"]!, N["E4"]!]),
            (N["F3"]!, [N["F3"]!, N["A3"]!, N["C4"]!]),
            (N["G3"]!, [N["G3"]!, N["D4"]!, N["G4"]!]),
        ]
        let mel = [N["G4"]!, N["E4"]!, N["C5"]!, N["D5"]!, N["E5"]!, N["C5"]!, N["A4"]!, N["G4"]!,
                   N["E4"]!, N["G4"]!, N["C5"]!, N["A4"]!, N["G4"]!, N["E4"]!, N["D4"]!, N["C4"]!]
        let step = 0.32
        var ns: [Note] = []
        for s in 0..<64 {
            let t = Double(s) * step
            let bar = (s / 4) % 4
            let ch = chords[bar]
            if s % 8 == 0 {
                for f in ch.pad { ns.append(Note(freq: f, start: t, dur: step * 7.5, type: .triangle, peak: 0.05)) }
                ns.append(Note(freq: ch.bass, start: t, dur: step * 7.5, type: .sine, peak: 0.06))
            }
            if s % 2 == 0 {
                ns.append(Note(freq: mel[s % mel.count], start: t, dur: step * 1.1, type: .triangle, peak: 0.07))
            }
        }
        // exact loop length so scheduleBuffer(.loops) is seamless
        let frames = AVAudioFrameCount(64.0 * step * sampleRate)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buf.frameLength = frames
        let p = buf.floatChannelData![0]
        for i in 0..<Int(frames) { p[i] = 0 }
        for n in ns { add(n, into: p, frames: Int(frames)) }
        for i in 0..<Int(frames) { p[i] = max(-1, min(1, p[i])) }
        return buf
    }
}
