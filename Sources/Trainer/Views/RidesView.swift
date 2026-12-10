import SwiftUI
import TrainerCore
import TrainerShared

struct RidesView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if model.rides.isEmpty {
                Text("Noch keine Fahrten. Nach dem Beenden einer Fahrt erscheint sie hier.")
                    .foregroundStyle(Theme.muted)
            }
            ForEach(model.rides) { r in
                NavigationLink {
                    RideDetailView(rideId: r.id)
                } label: {
                    RideRow(ride: r, uploading: model.uploading.contains(r.id))
                }
            }
            .onDelete { idx in
                for i in idx { model.delete(model.rides[i]) }
            }
        }
        .navigationTitle("Fahrten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
    }
}

struct RideRow: View {
    var ride: SavedRide
    var uploading: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(F.date(ride.startedAt)).font(.headline)
                Text("\(F.minutes(ride.summary.timerSec)) · \(F.n(ride.summary.distance / 1000, 1)) km · Ø \(F.n(ride.summary.avgPower)) W")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            UploadBadge(ride: ride, uploading: uploading)
        }
    }
}

struct UploadBadge: View {
    var ride: SavedRide
    var uploading: Bool

    var body: some View {
        if uploading {
            ProgressView()
        } else if ride.uploaded {
            Image(systemName: "checkmark.icloud.fill").foregroundStyle(Theme.ok)
        } else if ride.uploadError != nil {
            Image(systemName: "exclamationmark.icloud.fill").foregroundStyle(Theme.warn)
        } else {
            Image(systemName: "icloud").foregroundStyle(Theme.muted)
        }
    }
}

/// Alles zu einer Fahrt: Kennzahlen, Diagramme, Runden, Bestwerte, Upload.
struct RideDetailContent: View {
    @EnvironmentObject var model: AppModel
    var ride: SavedRide

    var body: some View {
        let s = ride.summary
        let allTime = Records.allTime(model.rides)
        VStack(spacing: 14) {
            Card {
                StatGrid(items: [
                    ("Zeit", F.short(s.timerSec)),
                    ("Strecke", "\(F.n(s.distance / 1000, 1)) km"),
                    ("Kalorienverbrauch", "\(F.n(s.kcal)) kcal"),
                    ("Ø Leistung", "\(F.n(s.avgPower)) W"),
                    ("NP", s.np.map { "\(F.n($0)) W" } ?? "–"),
                    ("Max. Leistung", "\(F.n(s.maxPower)) W"),
                    ("Ø Puls", s.avgHr.map { F.n($0) } ?? "–"),
                    ("Ø Trittfrequenz", s.avgCad.map { F.n($0) } ?? "–"),
                    ("Höhenmeter", "\(F.n(s.ascent)) m"),
                ])
            }
            Card {
                RideCharts(chart: ride.chart, avgPower: s.avgPower, band: model.hrBand)
            }
            if let z = ride.zone {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(z.name) (\(z.lo)–\(z.hi) bpm)").font(.headline)
                        GeometryReader { geo in
                            HStack(spacing: 0) {
                                Theme.c2.frame(width: geo.size.width * z.low)
                                Theme.ok.frame(width: geo.size.width * z.ok)
                                Theme.warn.frame(width: geo.size.width * z.high)
                            }
                            .clipShape(Capsule())
                        }
                        .frame(height: 10)
                        Text("\(Int((z.ok * 100).rounded())) % in der Zone, \(Int((z.high * 100).rounded())) % zu hoch, \(Int((z.low * 100).rounded())) % zu niedrig")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
            }
            if !ride.laps.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Runden").font(.headline)
                        ForEach(Array(ride.laps.enumerated()), id: \.offset) { i, lap in
                            HStack {
                                Text("\(i + 1)").font(.headline).foregroundStyle(Theme.accent).frame(width: 26, alignment: .leading)
                                Text(F.short(lap.timerSec)).monospacedDigit()
                                Spacer()
                                Text("Ø \(F.n(lap.avgPower)) W").monospacedDigit()
                                Text(lap.avgHr.map { "♥ \(F.n($0))" } ?? "").foregroundStyle(Theme.muted).frame(width: 60, alignment: .trailing)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bestwerte dieser Fahrt").font(.headline)
                    ForEach(Records.durations, id: \.self) { d in
                        if let w = ride.bests[d] {
                            HStack {
                                Text(Records.label(d))
                                Spacer()
                                if allTime[d]?.rideId == ride.id {
                                    Image(systemName: "trophy.fill").foregroundStyle(Color(hex: 0xffc24a))
                                }
                                Text("\(w) W").monospacedDigit().fontWeight(.semibold)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            UploadCard(ride: ride)
        }
    }
}

struct UploadCard: View {
    @EnvironmentObject var model: AppModel
    var ride: SavedRide

    var body: some View {
        let busy = model.uploading.contains(ride.id)
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    UploadBadge(ride: ride, uploading: busy)
                    Text(statusText(busy)).font(.subheadline)
                }
                if let e = ride.uploadError, !ride.uploaded, !busy {
                    Text(e).font(.caption).foregroundStyle(Theme.warn)
                }
                HStack {
                    if !ride.uploaded {
                        Button(ride.uploadError == nil ? "Zu Garmin hochladen" : "Erneut versuchen") {
                            Task { await model.upload(ride.id) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy)
                    }
                    ShareLink(item: model.store.fitURL(ride)) {
                        Label("FIT-Datei", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func statusText(_ busy: Bool) -> String {
        if busy { return "Wird zu Garmin Connect hochgeladen …" }
        if ride.uploaded { return ride.duplicate ? "War schon in Garmin Connect." : "In Garmin Connect hochgeladen." }
        if ride.uploadError != nil { return "Nicht hochgeladen." }
        return model.haToken.isEmpty ? "Für den Upload fehlt der Token in den Einstellungen." : "Noch nicht hochgeladen."
    }
}

struct RideDetailView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var rideId: String
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            if let ride = model.savedRide(rideId) {
                RideDetailContent(ride: ride)
                    .padding(16)
                Button("Fahrt löschen", role: .destructive) { confirmDelete = true }
                    .padding(.bottom, 30)
            }
        }
        .background(Theme.bg)
        .navigationTitle(model.savedRide(rideId).map { F.date($0.startedAt) } ?? "Fahrt")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Diese Fahrt vom iPhone löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                if let r = model.savedRide(rideId) { model.delete(r) }
                dismiss()
            }
        } message: {
            Text("In Garmin Connect bleibt sie erhalten.")
        }
    }
}

/// Erscheint nach dem Beenden einer Fahrt.
struct FinishView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var info: FinishInfo

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 14) {
                    if !info.records.isEmpty, let ride = model.savedRide(info.rideId) {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(info.records.count == 1 ? "Neuer Rekord!" : "Neue Rekorde!", systemImage: "trophy.fill")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(Color(hex: 0xffc24a))
                                ForEach(info.records, id: \.self) { d in
                                    Text("\(Records.label(d)): \(ride.bests[d] ?? 0) W").font(.headline)
                                }
                            }
                        }
                    }
                    if let ride = model.savedRide(info.rideId) {
                        RideDetailContent(ride: ride)
                    }
                }
                .padding(16)
            }
            .background(Theme.bg)
            if !info.records.isEmpty {
                ConfettiView().ignoresSafeArea()
            }
        }
        .navigationTitle("Fahrt gespeichert")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
    }
}
