import Foundation

/// Ein aufgezeichneter Messpunkt, einer pro Sekunde Fahrzeit.
public struct Sample: Codable, Equatable, Sendable {
    /// Unix-Zeit in Sekunden
    public var t: Int
    /// Leistung in Watt
    public var p: Int
    /// Trittfrequenz in U/min
    public var c: Int?
    /// Puls in bpm
    public var hr: Int?
    /// virtuelle Geschwindigkeit in m/s
    public var v: Double
    /// Strecke seit Start in m
    public var d: Double
    /// virtuelle Höhe in m
    public var alt: Double
    /// Steigung in Prozent (nur im Gang-Modus)
    public var sl: Double?

    public init(t: Int, p: Int, c: Int?, hr: Int?, v: Double, d: Double, alt: Double, sl: Double?) {
        self.t = t; self.p = p; self.c = c; self.hr = hr; self.v = v; self.d = d; self.alt = alt; self.sl = sl
    }
}

public enum RideEventKind: String, Codable, Sendable {
    case start
    case stop
}

public struct RideEvent: Codable, Equatable, Sendable {
    public var t: Int
    public var kind: RideEventKind

    public init(t: Int, kind: RideEventKind) {
        self.t = t; self.kind = kind
    }
}

/// Warum die Aufzeichnung gerade pausiert.
public enum PauseKind: String, Codable, Sendable {
    case manual
    case auto
}

/// Eine laufende (oder unterbrochene) Fahrt.
public struct Ride: Codable, Equatable, Sendable {
    public var id: String
    public var startedAt: Int
    public var samples: [Sample] = []
    public var events: [RideEvent] = []
    /// Startzeitpunkte weiterer Runden (Unix-Sekunden). Die erste Runde beginnt mit der Fahrt.
    public var lapStarts: [Int] = []
    public var pause: PauseKind?
    public var d: Double = 0
    public var alt: Double = 0

    public var paused: Bool { pause != nil }

    public init(now: Int) {
        id = "r\(now)"
        startedAt = now
        events = [RideEvent(t: now, kind: .start)]
    }
}

/// Zusammenfassung einer Fahrt oder einer Runde.
public struct RideSummary: Codable, Equatable, Sendable {
    public var timerSec: Int
    public var elapsedSec: Int
    public var distance: Double
    public var avgPower: Double
    public var maxPower: Double
    public var np: Double?
    public var avgCad: Double?
    public var maxCad: Double?
    public var avgHr: Double?
    public var maxHr: Double?
    public var avgSpeed: Double
    public var maxSpeed: Double
    public var kj: Double
    public var kcal: Double
    public var ascent: Double
}

/// Verkleinerte Verlaufsdaten für Diagramme.
public struct ChartData: Codable, Equatable, Sendable {
    /// Sekunden pro Punkt
    public var step: Int
    public var p: [Int]
    public var s: [Double?]
    public var h: [Int?]

    public init(step: Int, p: [Int], s: [Double?], h: [Int?]) {
        self.step = step; self.p = p; self.s = s; self.h = h
    }
}

/// Anteil der Zeit in, über und unter der Pulszone.
public struct ZoneStats: Codable, Equatable, Sendable {
    public var name: String
    public var lo: Int
    public var hi: Int
    public var ok: Double
    public var high: Double
    public var low: Double
}

/// Eine abgeschlossene, gespeicherte Fahrt (ohne Rohdaten; die stecken in der FIT-Datei).
public struct SavedRide: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var startedAt: Int
    public var summary: RideSummary
    public var laps: [RideSummary]
    public var chart: ChartData
    /// Beste Durchschnittsleistung je Dauer in Sekunden
    public var bests: [Int: Int]
    public var zone: ZoneStats?
    public var uploaded: Bool = false
    public var duplicate: Bool = false
    public var uploadError: String?

    public init(id: String, name: String, startedAt: Int, summary: RideSummary, laps: [RideSummary],
                chart: ChartData, bests: [Int: Int], zone: ZoneStats?) {
        self.id = id; self.name = name; self.startedAt = startedAt; self.summary = summary
        self.laps = laps; self.chart = chart; self.bests = bests; self.zone = zone
    }
}
