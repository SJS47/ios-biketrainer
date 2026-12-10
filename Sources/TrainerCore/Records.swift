import Foundation

/// Bestwerte: höchste Durchschnittsleistung über feste Dauern.
public enum Records {
    /// Dauern in Sekunden, für die Bestwerte geführt werden.
    public static let durations = [5, 60, 300, 1200, 3600]

    public static func label(_ seconds: Int) -> String {
        switch seconds {
        case ..<60: return "\(seconds) s"
        case ..<3600: return "\(seconds / 60) min"
        default: return "\(seconds / 3600) h"
        }
    }

    /// Beste Durchschnittsleistung je Dauer. Dauern länger als die Fahrt fehlen.
    public static func bestAverages(_ powers: [Int], durations: [Int] = durations) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for d in durations where d > 0 && powers.count >= d {
            var sum = powers[0..<d].reduce(0, +)
            var best = sum
            if powers.count > d {
                for i in d..<powers.count {
                    sum += powers[i] - powers[i - d]
                    if sum > best { best = sum }
                }
            }
            out[d] = Int((Double(best) / Double(d)).rounded())
        }
        return out
    }

    /// Stützstellen der Leistungskurve in Sekunden (enthält alle `durations`).
    public static let curvePoints = [1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 300, 420, 600, 900, 1200,
                                     1800, 2400, 3600, 5400, 7200]

    /// Beste Leistungskurve über alle Fahrten, sortiert nach Dauer.
    public static func bestCurve(_ rides: [SavedRide]) -> [(seconds: Int, watts: Int)] {
        let all = allTime(rides)
        return curvePoints.compactMap { d in all[d].map { (d, $0.watts) } }
    }

    /// Bisherige Bestwerte über alle Fahrten (Dauer → (Watt, Fahrt-ID)).
    public static func allTime(_ rides: [SavedRide]) -> [Int: (watts: Int, rideId: String, startedAt: Int)] {
        var out: [Int: (watts: Int, rideId: String, startedAt: Int)] = [:]
        for r in rides {
            for (d, w) in r.bests where w > (out[d]?.watts ?? 0) {
                out[d] = (w, r.id, r.startedAt)
            }
        }
        return out
    }

    /// Dauern, bei denen die neue Fahrt einen Rekord aufstellt (nur wenn es schon frühere Werte gab).
    public static func newRecords(_ bests: [Int: Int], previous: [SavedRide]) -> [Int] {
        let old = allTime(previous)
        return durations.filter { d in
            guard let w = bests[d], let prev = old[d] else { return false }
            return w > prev.watts
        }
    }

    /// FTP-Schätzung: 95 % der besten 20 Minuten aus den letzten `days` Tagen.
    public static func estimatedFTP(_ rides: [SavedRide], now: Int, days: Int = 90) -> Int? {
        let cutoff = now - days * 86_400
        let best = rides.filter { $0.startedAt >= cutoff }.compactMap { $0.bests[1200] }.max()
        return best.map { Int((Double($0) * 0.95).rounded()) }
    }

    public struct Week: Identifiable, Equatable, Sendable {
        public var id: Int { start }
        /// Montag 0 Uhr, Unix-Sekunden
        public var start: Int
        public var seconds: Int
        public var kj: Double
        public var rides: Int
    }

    /// Wochensummen der letzten `count` Wochen, älteste zuerst.
    public static func weeks(_ rides: [SavedRide], now: Date, count: Int = 8, calendar: Calendar) -> [Week] {
        var cal = calendar
        cal.firstWeekday = 2
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        var out: [Week] = []
        for back in stride(from: count - 1, through: 0, by: -1) {
            guard let s = cal.date(byAdding: .weekOfYear, value: -back, to: thisWeek),
                  let e = cal.date(byAdding: .weekOfYear, value: 1, to: s) else { continue }
            let lo = Int(s.timeIntervalSince1970), hi = Int(e.timeIntervalSince1970)
            let inWeek = rides.filter { $0.startedAt >= lo && $0.startedAt < hi }
            out.append(Week(start: lo, seconds: inWeek.reduce(0) { $0 + $1.summary.timerSec },
                            kj: inWeek.reduce(0) { $0 + $1.summary.kj }, rides: inWeek.count))
        }
        return out
    }
}
