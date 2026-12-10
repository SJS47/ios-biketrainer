import Foundation

/// Fahrer, Rad und Trainer – die Werte aus den Einstellungen, die die Physik braucht.
public struct RiderSetup: Equatable, Sendable {
    public var mass: Double
    public var crr: Double
    public var cda: Double
    public var chainring: Double
    public var cog: Double
    public var maxPower: Double

    public init(mass: Double = 85, crr: Double = 0.004, cda: Double = 0.32, chainring: Double = 40, cog: Double = 14, maxPower: Double = 600) {
        self.mass = mass; self.crr = crr; self.cda = cda; self.chainring = chainring; self.cog = cog; self.maxPower = maxPower
    }

    public var baseRatio: Double { chainring / max(cog, 1) }
}

public enum TrainerMode: String, Codable, Sendable {
    case gears
    case erg
}

public enum Physics {
    /// 24 virtuelle Übersetzungen (Kettenblatt / Ritzel), leicht nach schwer.
    public static let gears: [Double] = [0.75, 0.87, 0.99, 1.11, 1.23, 1.38, 1.53, 1.68, 1.86, 2.04, 2.22, 2.40,
                                         2.61, 2.82, 3.03, 3.24, 3.49, 3.74, 3.99, 4.24, 4.54, 4.84, 5.14, 5.49]
    /// Radumfang in m (700 × 38c), nur wenn der Trainer kein Tempo liefert.
    public static let wheel = 2.105

    public static func ratio(gear: Int) -> Double {
        gears[min(max(gear, 1), gears.count) - 1]
    }

    /// Virtuelle Geschwindigkeit in m/s.
    public static func virtualSpeed(speedKmh: Double?, cadence: Double?, gear: Int, setup: RiderSetup) -> Double {
        let r = ratio(gear: gear)
        if let s = speedKmh, s > 0.5 { return (s / 3.6) * (r / setup.baseRatio) }
        if let c = cadence, c > 0 { return (c / 60) * r * wheel }
        return 0
    }

    /// Leistung, die bei Tempo v (m/s) und Steigung (Prozent) nötig ist.
    public static func powerForSpeed(_ v: Double, slopePct: Double, setup: RiderSetup) -> Double {
        let th = atan(slopePct / 100)
        let m = setup.mass
        return v * (m * 9.81 * (setup.crr * cos(th) + sin(th)) + 0.5 * 1.2 * setup.cda * v * v)
    }

    /// Zielleistung für den Trainer.
    public static func targetPower(mode: TrainerMode, ergTarget: Double, speed v: Double, slopePct: Double, setup: RiderSetup) -> Int {
        var w: Double
        if mode == .erg { w = ergTarget } else { w = v < 0.4 ? 0 : powerForSpeed(v, slopePct: slopePct, setup: setup) }
        w = max(0, min(setup.maxPower, w))
        return Int(w.rounded())
    }

    /// Ersatz für Trainer ohne Leistungsvorgabe: Gang als Zusatzsteigung.
    public static func simGrade(mode: TrainerMode, gear: Int, slopePct: Double, setup: RiderSetup) -> Double {
        let extra = mode == .erg ? 0 : (ratio(gear: gear) / setup.baseRatio - 1) * 3
        return slopePct + extra
    }

    /// Höhengewinn für eine Strecke bei Steigung (Prozent).
    public static func climb(distance: Double, slopePct: Double) -> Double {
        distance * sin(atan(slopePct / 100))
    }
}
