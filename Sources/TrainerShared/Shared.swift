import Foundation
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Farben (wie die Web-App: dunkel, Orange als Akzent)

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255,
                  opacity: opacity)
    }
}

public enum Theme {
    public static let bg = Color(hex: 0x1a1511)
    public static let surface = Color(hex: 0x231c16)
    public static let surface2 = Color(hex: 0x2d241d)
    public static let line = Color(hex: 0x3e3229)
    public static let text = Color(hex: 0xf3ece3)
    public static let muted = Color(hex: 0xa6978a)
    public static let accent = Color(hex: 0xff8a2a)
    public static let accentInk = Color(hex: 0x2a1606)
    public static let ok = Color(hex: 0x8bd49a)
    public static let warn = Color(hex: 0xff6b57)
    public static let c2 = Color(hex: 0x7fb5c8)

    /// Farbe einer Intensitätszone (0 = keine, 1–6).
    public static func zone(_ z: Int) -> Color {
        switch z {
        case 1: return Color(hex: 0x8fa3b0)
        case 2: return Color(hex: 0x5fb0d8)
        case 3: return Color(hex: 0x6fcf8a)
        case 4: return Color(hex: 0xffc24a)
        case 5: return Color(hex: 0xff8a2a)
        case 6: return Color(hex: 0xff4f5e)
        default: return Color(hex: 0x6b5a4c)
        }
    }

    public static func zoneName(_ z: Int) -> String {
        switch z {
        case 1: return "Regeneration"
        case 2: return "Grundlage"
        case 3: return "Tempo"
        case 4: return "Schwelle"
        case 5: return "VO2max"
        case 6: return "Anaerob"
        default: return "–"
        }
    }
}

// MARK: - Live-Aktivität (Sperrbildschirm und Dynamic Island)

#if canImport(ActivityKit)
public struct TrainerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var power: Int
        public var gear: Int
        public var ergTarget: Int
        public var isErg: Bool
        public var hr: Int?
        public var cadence: Int?
        /// Intensitätszone 0–6 für die Farbe
        public var zone: Int
        /// Fahrzeit in Sekunden zum Zeitpunkt der Aktualisierung
        public var elapsed: Int
        /// Gesetzt, solange die Uhr läuft: Zeitpunkt, an dem die Fahrzeit 0 gewesen wäre
        public var timerStart: Date?
        public var distanceKm: Double
        public var status: String

        public init(power: Int, gear: Int, ergTarget: Int, isErg: Bool, hr: Int?, cadence: Int?, zone: Int,
                    elapsed: Int, timerStart: Date?, distanceKm: Double, status: String) {
            self.power = power; self.gear = gear; self.ergTarget = ergTarget; self.isErg = isErg
            self.hr = hr; self.cadence = cadence; self.zone = zone; self.elapsed = elapsed
            self.timerStart = timerStart; self.distanceKm = distanceKm; self.status = status
        }
    }

    public var startedAt: Date

    public init(startedAt: Date) {
        self.startedAt = startedAt
    }
}
#endif

public enum SharedFormat {
    public static func clock(_ sec: Int) -> String {
        let s = max(0, sec)
        return String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
    }

    public static func km(_ v: Double) -> String {
        String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }
}
