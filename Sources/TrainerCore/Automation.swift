import Foundation

/// Auto-Start und Auto-Pause anhand von Treten oder Nicht-Treten.
public struct AutoPauseLogic: Sendable {
    public enum Action: Equatable, Sendable {
        case start, pause, resume
    }

    public enum RideState: Equatable, Sendable {
        case none, recording, autoPaused, manualPaused
    }

    /// Sekunden Treten, bevor eine neue Fahrt automatisch startet
    public var startAfter: Double = 3
    /// Sekunden ohne Treten bis zur Auto-Pause
    public var pauseAfter: Double = 5
    /// Sekunden Treten, bis es nach einer Auto-Pause weitergeht
    public var resumeAfter: Double = 2

    var pedaling = false
    var changedAt: Double = 0
    var started = false

    public init() {}

    /// `pedaling`: Kurbel dreht sich bzw. Leistung liegt an. Gibt höchstens eine Aktion zurück.
    public mutating func update(now: Double, pedaling p: Bool, state: RideState, autoStart: Bool, autoPause: Bool) -> Action? {
        // Erster Aufruf: ab jetzt zählen, sonst würde sofort pausiert (Zeit seit 1970 statt seit Start)
        if !started { started = true; pedaling = p; changedAt = now }
        if p != pedaling { pedaling = p; changedAt = now }
        let held = now - changedAt
        switch state {
        case .none:
            if autoStart && p && held >= startAfter { changedAt = now; return .start }
        case .recording:
            if autoPause && !p && held >= pauseAfter { return .pause }
        case .autoPaused:
            if p && held >= resumeAfter { return .resume }
        case .manualPaused:
            break
        }
        return nil
    }

    public static func isPedaling(cadence: Double?, power: Int?) -> Bool {
        (cadence ?? 0) > 5 || (power ?? 0) > 15
    }
}

/// Unterdrückt doppelte Schaltsignale (z. B. Zwift Click sendet manchmal zweimal).
public struct ShiftGuard: Sendable {
    public static let window = 0.18
    /// Wiederholung beim Gedrückthalten: erst nach 0,9 s, dann alle 0,3 s, höchstens 6-mal
    public static let holdDelay = 0.9
    public static let holdInterval = 0.3
    public static let holdMax = 6

    var lastDir = 0
    var lastT = -1.0

    public init() {}

    /// `dir`: +1 hoch, −1 runter. Gibt false zurück, wenn das Signal ein Doppel ist.
    public mutating func allow(_ dir: Int, now: Double) -> Bool {
        if dir == lastDir && now - lastT < Self.window { return false }
        lastDir = dir; lastT = now
        return true
    }
}

/// Verkleinert Verläufe für Diagramme (wie in der Web-App).
public enum Downsample {
    public enum Key { case power, slope, hr }

    public static func condense(_ src: [Sample], start: Int = 0, key: Key, maxPoints: Int, smooth: Int) -> (values: [Double?], step: Int) {
        let n = src.count - start
        guard n > 0 else { return ([], 1) }
        let step = max(1, Int((Double(n) / Double(maxPoints)).rounded(.up)))
        var vals: [Double?] = []
        var end = src.count
        while end > start {
            switch key {
            case .power:
                let from = max(0, end - max(step, smooth))
                var a = 0
                for j in from..<end { a += src[j].p }
                vals.append(Double(a) / Double(end - from))
            case .hr:
                var a = 0, c = 0
                for j in max(start, end - step)..<end { if let v = src[j].hr, v > 0 { a += v; c += 1 } }
                vals.append(c > 0 ? Double(a) / Double(c) : nil)
            case .slope:
                vals.append(src[end - 1].sl)
            }
            end -= step
        }
        return (vals.reversed(), step)
    }

    public static func chart(_ samples: [Sample], maxPoints: Int = 240) -> ChartData {
        let p = condense(samples, key: .power, maxPoints: maxPoints, smooth: 5)
        let s = condense(samples, key: .slope, maxPoints: maxPoints, smooth: 1)
        let h = condense(samples, key: .hr, maxPoints: maxPoints, smooth: 1)
        return ChartData(step: p.step,
                         p: p.values.map { Int(($0 ?? 0).rounded()) },
                         s: s.values,
                         h: h.values.map { $0.map { Int($0.rounded()) } })
    }
}
