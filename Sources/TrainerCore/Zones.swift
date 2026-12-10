import Foundation

// MARK: - Pulszonen-Training (Warnung über/unter der Zone)

public enum HRZoneChoice: String, Codable, CaseIterable, Sendable {
    case z1, z2, z3, z4, z5, custom

    public var label: String {
        switch self {
        case .z1: return "Zone 1 (50–60 %)"
        case .z2: return "Zone 2 (60–70 %)"
        case .z3: return "Zone 3 (70–80 %)"
        case .z4: return "Zone 4 (80–90 %)"
        case .z5: return "Zone 5 (90–100 %)"
        case .custom: return "Eigene Grenzen"
        }
    }

    var percent: (Double, Double) {
        switch self {
        case .z1: return (50, 60)
        case .z2, .custom: return (60, 70)
        case .z3: return (70, 80)
        case .z4: return (80, 90)
        case .z5: return (90, 100)
        }
    }
}

public struct HRBand: Equatable, Sendable {
    public var lo: Int
    public var hi: Int
    public var name: String
}

public enum ZoneState: String, Sendable {
    case off, nodata, ok, high, low
}

public enum HRZones {
    public static func band(enabled: Bool, choice: HRZoneChoice, hrMax: Int, lo: Int, hi: Int) -> HRBand? {
        guard enabled else { return nil }
        if choice == .custom { return HRBand(lo: min(lo, hi), hi: max(lo, hi), name: "Eigene Zone") }
        let p = choice.percent
        return HRBand(lo: Int((Double(hrMax) * p.0 / 100).rounded()), hi: Int((Double(hrMax) * p.1 / 100).rounded()),
                      name: "Zone \(choice.rawValue.dropFirst())")
    }

    public static func state(_ band: HRBand?, hr: Int?) -> ZoneState {
        guard let band else { return .off }
        guard let hr, hr > 0 else { return .nodata }
        return hr > band.hi ? .high : hr < band.lo ? .low : .ok
    }

    public static func stats(_ samples: [Sample], band: HRBand?) -> ZoneStats? {
        guard let band else { return nil }
        var ok = 0, high = 0, low = 0
        for s in samples {
            guard let hr = s.hr, hr > 0 else { continue }
            if hr > band.hi { high += 1 } else if hr < band.lo { low += 1 } else { ok += 1 }
        }
        let n = Double(ok + high + low)
        guard n > 0 else { return nil }
        return ZoneStats(name: band.name, lo: band.lo, hi: band.hi, ok: Double(ok) / n, high: Double(high) / n, low: Double(low) / n)
    }
}

/// Entscheidet, wann gewarnt wird: erst nach `delay` Sekunden außerhalb, dann alle `repeat` Sekunden.
public struct ZoneAlarm: Sendable {
    public private(set) var state: ZoneState = .off
    var since: Double = 0
    var last: Double = -.infinity

    public init() {}

    public mutating func reset() { state = .off; since = 0; last = -.infinity }

    /// Gibt `.high` oder `.low` zurück, wenn jetzt gewarnt werden soll.
    public mutating func tick(now: Double, state st: ZoneState, riding: Bool, delay: Double, repeatEvery: Double) -> ZoneState? {
        if st != state { state = st; since = now; last = -.infinity }
        guard riding, st == .high || st == .low else { return nil }
        guard now - since >= delay, now - last >= max(5, repeatEvery) else { return nil }
        last = now
        return st
    }
}

// MARK: - Farbzonen fürs Cockpit-Glühen

public enum IntensityZones {
    /// Leistungszone 1–6 nach Coggan, bezogen auf die FTP.
    public static func power(_ watts: Double, ftp: Double) -> Int {
        guard ftp > 0, watts > 0 else { return 0 }
        let r = watts / ftp
        switch r {
        case ..<0.56: return 1
        case ..<0.76: return 2
        case ..<0.91: return 3
        case ..<1.06: return 4
        case ..<1.21: return 5
        default: return 6
        }
    }

    /// Pulszone 1–5 in Prozent der maximalen Herzfrequenz.
    public static func heartRate(_ hr: Int?, hrMax: Int) -> Int {
        guard let hr, hr > 0, hrMax > 0 else { return 0 }
        let r = Double(hr) / Double(hrMax)
        switch r {
        case ..<0.6: return 1
        case ..<0.7: return 2
        case ..<0.8: return 3
        case ..<0.9: return 4
        default: return 5
        }
    }
}
