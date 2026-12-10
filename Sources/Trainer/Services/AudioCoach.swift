import Foundation
import AVFoundation

/// Warntöne, Schaltklick und Sprachansagen.
/// Nutzt die Wiedergabe-Kategorie: klingt auch bei Stumm-Schalter und macht Musik währenddessen leiser.
final class AudioCoach: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    enum Tone { case high, low, shiftUp, shiftDown, record }

    private let synth = AVSpeechSynthesizer()
    private var players: [AVAudioPlayer] = []
    private var toneCache: [Tone: Data] = [:]
    private var activeUntil = Date.distantPast
    private var deactivateWork: DispatchWorkItem?
    private lazy var voice: AVSpeechSynthesisVoice? = {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "de-DE" }
            .max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: "de-DE")
    }()

    override init() {
        super.init()
        synth.delegate = self
    }

    // MARK: Audio-Sitzung

    private func activate(duck: Bool) {
        deactivateWork?.cancel()
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: duck ? .voicePrompt : .default,
                              options: duck ? [.duckOthers, .interruptSpokenAudioAndMixWithOthers] : [.mixWithOthers])
            try s.setActive(true)
        } catch {
            log("Audio: Sitzung nicht verfügbar (\(error.localizedDescription))")
        }
    }

    private func scheduleDeactivate(after seconds: TimeInterval) {
        activeUntil = max(activeUntil, Date().addingTimeInterval(seconds))
        deactivateWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.synth.isSpeaking, Date() >= self.activeUntil else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        deactivateWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.3, execute: work)
    }

    // MARK: Töne

    func play(_ tone: Tone) {
        let duck = tone == .high || tone == .low || tone == .record
        activate(duck: duck)
        let data = toneCache[tone] ?? Self.wav(for: tone)
        toneCache[tone] = data
        do {
            let p = try AVAudioPlayer(data: data)
            p.volume = (tone == .shiftUp || tone == .shiftDown) ? 0.5 : 1
            p.play()
            players.removeAll { !$0.isPlaying }
            players.append(p)
            scheduleDeactivate(after: p.duration)
        } catch {
            log("Audio: Ton nicht abspielbar (\(error.localizedDescription))")
        }
    }

    // MARK: Sprache

    func say(_ text: String) {
        activate(duck: true)
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        u.preUtteranceDelay = 0.15
        synth.speak(u)
        log("Ansage: \(text)")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        scheduleDeactivate(after: 0.2)
    }

    // MARK: Tonerzeugung (16-Bit-PCM-WAV)

    private static func wav(for tone: Tone) -> Data {
        switch tone {
        case .high: return wav([(880, 0.16, 0), (880, 0.16, 0.26), (880, 0.16, 0.52)])
        case .low: return wav([(330, 0.4, 0), (330, 0.4, 0.55)])
        case .shiftUp: return wav([(2400, 0.018, 0)], click: true)
        case .shiftDown: return wav([(1500, 0.022, 0)], click: true)
        case .record: return wav([(660, 0.12, 0), (880, 0.12, 0.13), (1320, 0.3, 0.26)])
        }
    }

    /// Folge von (Frequenz, Dauer, Versatz) als WAV.
    static func wav(_ seq: [(Double, Double, Double)], click: Bool = false) -> Data {
        let rate = 22050.0
        let total = (seq.map { $0.2 + $0.1 }.max() ?? 0) + (click ? 0.02 : 0.1)
        let n = Int(total * rate)
        var pcm = [Int16](repeating: 0, count: n)
        for (f, d, off) in seq {
            let s0 = Int(off * rate), len = Int(d * rate)
            for i in 0..<len where s0 + i < n {
                let env: Double
                if click {
                    env = exp(-Double(i) / (0.004 * rate))
                } else {
                    env = max(0, min(1, Double(i) / (0.02 * rate), Double(len - i) / (0.04 * rate)))
                }
                pcm[s0 + i] = Int16(sin(2 * .pi * f * Double(i) / rate) * 0.8 * 32767 * env)
            }
        }
        var data = Data()
        func put32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func put16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); put32(UInt32(36 + n * 2))
        data.append(contentsOf: Array("WAVE".utf8)); data.append(contentsOf: Array("fmt ".utf8))
        put32(16); put16(1); put16(1); put32(UInt32(rate)); put32(UInt32(rate) * 2); put16(2); put16(16)
        data.append(contentsOf: Array("data".utf8)); put32(UInt32(n * 2))
        for s in pcm { put16(UInt16(bitPattern: s)) }
        return data
    }
}
