import Foundation
import TrainerCore
#if canImport(UIKit)
import UIKit
#endif

/// Vorführmodus für automatische Bildschirmfotos im Simulator.
/// Wird nur mit dem Startargument `-screenshots YES` aktiv, im normalen Betrieb nie.
enum ScreenshotMode {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "screenshots") }
    /// Welches Blatt geöffnet werden soll: devices, settings, zone, rides, stats, log, finish
    static var sheet: String? { UserDefaults.standard.string(forKey: "sheet") }
    /// `charts` scrollt im Cockpit zu den Diagrammen
    static var scroll: String? { UserDefaults.standard.string(forKey: "scroll") }
    /// `landscape` dreht die App ins Querformat (der Simulator kann das per Befehl nicht)
    static var orientation: String? { UserDefaults.standard.string(forKey: "orientation") }

    #if canImport(UIKit)
    static func applyOrientation() {
        guard let o = orientation, o != "none" else { return }
        // Auf dem iPad dreht das Skript das Simulatorfenster; eine Anfrage aus der App
        // lehnt iPadOS ab und stört dabei ein offenes Blatt.
        if UIDevice.current.userInterfaceIdiom == .pad { return }
        let mask: UIInterfaceOrientationMask = o == "landscape" ? .landscapeRight : .portrait
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                log("Vorführmodus: Drehen nicht möglich (\(error.localizedDescription))")
            }
        }
    }
    #endif
}

/// Wiederholbarer Zufall, damit die Beispieldaten bei jedem Lauf gleich aussehen.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum DemoData {
    /// Eine Fahrt mit Intervallen, Steigung und langsam steigendem Puls.
    static func samples(start: Int, seconds: Int, ftp: Double, seed: UInt64) -> [Sample] {
        var rng = SeededRandom(seed)
        var out: [Sample] = []
        out.reserveCapacity(seconds)
        var d = 0.0, alt = 0.0
        let levels = [0.62, 0.80, 0.97, 0.70, 1.08, 0.66]
        for i in 0..<seconds {
            let level = levels[(i / 240) % levels.count]
            let p = max(0, level * ftp + 22 * sin(Double(i) / 17) + Double.random(in: -18...18, using: &rng))
            let slope = ((2.0 + 3.0 * sin(Double(i) / 300)) * 10).rounded() / 10
            let v = max(3, 10.5 - slope * 0.55 + Double.random(in: -0.3...0.3, using: &rng))
            d += v
            alt += Physics.climb(distance: v, slopePct: slope)
            let hr = Int(116 + Double(i) / Double(max(seconds, 1)) * 26 + (p - ftp * 0.7) / 9)
            out.append(Sample(t: start + i, p: Int(p.rounded()), c: Int((86 + Double.random(in: -4...4, using: &rng)).rounded()),
                              hr: max(90, hr), v: v, d: d, alt: alt, sl: slope))
        }
        return out
    }

    static func ride(start: Int, seconds: Int, ftp: Double, seed: UInt64, laps: [Int] = []) -> Ride {
        var r = Ride(now: start)
        r.samples = samples(start: start, seconds: seconds, ftp: ftp, seed: seed)
        r.d = r.samples.last?.d ?? 0
        r.alt = r.samples.last?.alt ?? 0
        r.lapStarts = laps.map { start + $0 }
        return r
    }
}
