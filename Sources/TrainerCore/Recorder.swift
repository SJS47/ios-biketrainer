import Foundation

/// Aufzeichnung: Start, Pause, Runden, ein Messpunkt pro Sekunde und Abschluss.
public enum Recorder {
    public static func pause(_ r: inout Ride, now: Int, kind: PauseKind) {
        guard !r.paused else { return }
        r.pause = kind
        r.events.append(RideEvent(t: now, kind: .stop))
    }

    public static func resume(_ r: inout Ride, now: Int) {
        guard r.paused else { return }
        r.pause = nil
        r.events.append(RideEvent(t: now, kind: .start))
    }

    /// Neue Runde ab jetzt. Gibt false zurück, wenn die laufende Runde noch leer ist.
    @discardableResult
    public static func lap(_ r: inout Ride, now: Int) -> Bool {
        let lastStart = r.lapStarts.last ?? r.startedAt
        guard r.samples.contains(where: { $0.t >= lastStart && $0.t < now }) else { return false }
        r.lapStarts.append(now)
        return true
    }

    /// Nimmt höchstens einen Messpunkt pro Sekunde auf. Gibt true zurück, wenn einer dazukam.
    @discardableResult
    public static func tick(_ r: inout Ride, now: Int, power: Int, cadence: Int?, hr: Int?, speed v: Double, mode: TrainerMode, slope: Double) -> Bool {
        guard !r.paused else { return false }
        let last = r.samples.last
        if let last, last.t >= now { return false }
        let ev = r.events.last
        let resumed = last != nil && ev != nil && ev!.kind == .start && ev!.t > last!.t
        let dt = (last == nil || resumed) ? 1 : min(5, now - last!.t)
        r.d += v * Double(dt)
        if mode == .gears { r.alt += Physics.climb(distance: v * Double(dt), slopePct: slope) }
        r.samples.append(Sample(t: now, p: max(0, power), c: cadence, hr: hr, v: v, d: r.d, alt: r.alt,
                                sl: mode == .gears ? slope : nil))
        return true
    }

    public static func rideName(startedAt: Int, timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(startedAt)))
        return String(format: "trainer_%04d-%02d-%02d_%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }

    /// Schließt die Fahrt ab: FIT-Datei und gespeicherte Zusammenfassung.
    public static func finish(_ ride: Ride, band: HRBand?, timeZone: TimeZone) throws -> (SavedRide, Data) {
        var r = ride
        guard let end = r.samples.last?.t else { throw FitEncoder.FitError.empty }
        if !r.paused { r.events.append(RideEvent(t: end, kind: .stop)) }
        let offsetMin = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(r.startedAt))) / 60
        let fit = try FitEncoder.build(samples: r.samples, events: r.events, lapStarts: r.lapStarts, tzOffsetMin: offsetMin)
        let laps = Summary.lapSummaries(samples: r.samples, lapStarts: r.lapStarts)
        let saved = SavedRide(
            id: r.id,
            name: rideName(startedAt: r.startedAt, timeZone: timeZone),
            startedAt: r.startedAt,
            summary: Summary.summarize(r.samples),
            laps: laps.count > 1 ? laps : [],
            chart: Downsample.chart(r.samples),
            bests: Records.bestAverages(r.samples.map { $0.p }, durations: Records.curvePoints),
            zone: HRZones.stats(r.samples, band: band)
        )
        return (saved, fit)
    }
}
