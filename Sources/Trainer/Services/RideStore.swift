import Foundation
import TrainerCore

/// Speichert Fahrten als JSON (Zusammenfassung) und FIT-Datei im Dokumente-Ordner der App.
/// Der Ordner ist in der Dateien-App unter „Auf meinem iPhone → Trainer“ sichtbar.
final class RideStore {
    let base: URL
    let ridesDir: URL
    let currentURL: URL

    init(base: URL? = nil) {
        let docs = base ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.base = docs
        ridesDir = docs.appendingPathComponent("Fahrten", isDirectory: true)
        currentURL = docs.appendingPathComponent(".laufende-fahrt.json")
        try? FileManager.default.createDirectory(at: ridesDir, withIntermediateDirectories: true)
    }

    private var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }

    func jsonURL(_ ride: SavedRide) -> URL { ridesDir.appendingPathComponent("\(ride.name).json") }
    func fitURL(_ ride: SavedRide) -> URL { ridesDir.appendingPathComponent("\(ride.name).fit") }

    func loadAll() -> [SavedRide] {
        let files = (try? FileManager.default.contentsOfDirectory(at: ridesDir, includingPropertiesForKeys: nil)) ?? []
        let rides = files.filter { $0.pathExtension == "json" }.compactMap { url -> SavedRide? in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(SavedRide.self, from: data)
        }
        return rides.sorted { $0.startedAt > $1.startedAt }
    }

    func save(_ ride: SavedRide, fit: Data? = nil) throws {
        if let fit { try fit.write(to: fitURL(ride), options: .atomic) }
        try encoder.encode(ride).write(to: jsonURL(ride), options: .atomic)
    }

    func fitData(_ ride: SavedRide) -> Data? {
        try? Data(contentsOf: fitURL(ride))
    }

    func delete(_ ride: SavedRide) {
        try? FileManager.default.removeItem(at: jsonURL(ride))
        try? FileManager.default.removeItem(at: fitURL(ride))
    }

    // MARK: Laufende Fahrt (übersteht Absturz und Beenden der App)

    func saveCurrent(_ ride: Ride?) {
        guard let ride else {
            try? FileManager.default.removeItem(at: currentURL)
            return
        }
        if let data = try? encoder.encode(ride) { try? data.write(to: currentURL, options: .atomic) }
    }

    func loadCurrent() -> Ride? {
        guard let data = try? Data(contentsOf: currentURL),
              var ride = try? JSONDecoder().decode(Ride.self, from: data),
              !ride.samples.isEmpty else { return nil }
        if !ride.paused, let last = ride.samples.last {
            ride.pause = .manual
            ride.events.append(RideEvent(t: last.t, kind: .stop))
        }
        return ride
    }
}
