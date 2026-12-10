import Foundation

public enum Summary {
    /// Fasst Messpunkte zusammen. `previous` ist der Messpunkt direkt vor dem Abschnitt
    /// (bei Runden), damit Strecke und Höhenmeter nahtlos anschließen.
    public static func summarize(_ rec: [Sample], previous: Sample? = nil) -> RideSummary {
        let n = Double(max(rec.count, 1))
        let last = rec.last
        let baseD = previous?.d ?? 0
        let distance = max(0, (last?.d ?? baseD) - baseD)
        let kj = rec.reduce(0.0) { $0 + Double($1.p) } / 1000

        var np: Double?
        if rec.count >= 30 {
            var win = 0.0, acc = 0.0, cnt = 0.0
            for i in rec.indices {
                win += Double(rec[i].p)
                if i >= 30 { win -= Double(rec[i - 30].p) }
                if i >= 29 { acc += pow(win / 30, 4); cnt += 1 }
            }
            np = pow(acc / cnt, 0.25)
        }

        var ascent = 0.0
        var prevAlt = previous?.alt
        for s in rec {
            if let pa = prevAlt, s.alt - pa > 0 { ascent += s.alt - pa }
            prevAlt = s.alt
        }

        let hrs = rec.compactMap { $0.hr }.filter { $0 > 0 }
        let cads = rec.compactMap { $0.c }.filter { $0 > 0 }
        let maxCad = rec.compactMap { $0.c }.max() ?? 0
        let maxHr = rec.compactMap { $0.hr }.max() ?? 0

        return RideSummary(
            timerSec: rec.count,
            elapsedSec: rec.isEmpty ? 0 : (rec[rec.count - 1].t - rec[0].t + 1),
            distance: distance,
            avgPower: rec.reduce(0.0) { $0 + Double($1.p) } / n,
            maxPower: Double(rec.map { $0.p }.max() ?? 0),
            np: np,
            avgCad: cads.isEmpty ? nil : Double(cads.reduce(0, +)) / Double(cads.count),
            maxCad: maxCad > 0 ? Double(maxCad) : nil,
            avgHr: hrs.isEmpty ? nil : Double(hrs.reduce(0, +)) / Double(hrs.count),
            maxHr: maxHr > 0 ? Double(maxHr) : nil,
            avgSpeed: rec.isEmpty ? 0 : distance / Double(rec.count),
            maxSpeed: rec.map { $0.v }.max() ?? 0,
            kj: kj,
            kcal: kj, // Wirkungsgrad ~24 %: kJ ≈ kcal
            ascent: ascent
        )
    }

    /// Teilt die Messpunkte an den Rundenstarts auf. Leere Runden fallen weg.
    public static func lapRanges(samples: [Sample], lapStarts: [Int]) -> [Range<Int>] {
        guard !samples.isEmpty else { return [] }
        var ranges: [Range<Int>] = []
        var begin = 0
        for start in lapStarts.sorted() {
            guard let idx = samples.firstIndex(where: { $0.t >= start }) else { break }
            if idx > begin { ranges.append(begin..<idx); begin = idx }
        }
        ranges.append(begin..<samples.count)
        return ranges
    }

    public static func lapSummaries(samples: [Sample], lapStarts: [Int]) -> [RideSummary] {
        lapRanges(samples: samples, lapStarts: lapStarts).map { r in
            summarize(Array(samples[r]), previous: r.lowerBound > 0 ? samples[r.lowerBound - 1] : nil)
        }
    }
}
