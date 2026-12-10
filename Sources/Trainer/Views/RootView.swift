import SwiftUI
import TrainerCore
import TrainerShared

enum Sheet: String, Identifiable {
    case devices, settings, zone, rides, stats, log
    var id: String { rawValue }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @State private var sheet: Sheet?
    @State private var confirmFinish = false

    var body: some View {
        CockpitView(sheet: $sheet, confirmFinish: $confirmFinish)
            .overlay(alignment: .bottom) {
                if let t = model.toast {
                    ToastView(text: t)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: model.toast)
            .sheet(item: $sheet) { s in
                NavigationStack {
                    switch s {
                    case .devices: DevicesView()
                    case .settings: SettingsView()
                    case .zone: ZoneSettingsView()
                    case .rides: RidesView()
                    case .stats: StatsView()
                    case .log: LogView()
                    }
                }
                .environmentObject(model)
                .environment(\.locale, Locale(identifier: "de_DE"))
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
            }
            .sheet(item: $model.finished) { info in
                NavigationStack {
                    FinishView(info: info)
                }
                .environmentObject(model)
                .environment(\.locale, Locale(identifier: "de_DE"))
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
            }
            .confirmationDialog("Fahrt beenden und speichern?", isPresented: $confirmFinish, titleVisibility: .visible) {
                Button("Beenden und speichern") { model.finishRide() }
                Button("Verwerfen", role: .destructive) { model.discardRide() }
                Button("Abbrechen", role: .cancel) {}
            }
            .alert("Unterbrochene Fahrt", isPresented: Binding(get: { model.pendingResume != nil }, set: { _ in })) {
                Button("Weiterfahren") { model.resumePending(finish: false) }
                Button("Beenden und speichern") { model.resumePending(finish: true) }
                Button("Verwerfen", role: .destructive) { model.discardPending() }
            } message: {
                if let r = model.pendingResume {
                    Text("Vom \(F.date(r.startedAt)), \(F.minutes(r.samples.count)) aufgezeichnet.")
                }
            }
            .onAppear {
                guard ScreenshotMode.isOn else { return }
                // Erst drehen, wenn das Fenster steht (sofort nach dem Start lehnt iOS ab)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { ScreenshotMode.applyOrientation() }
                model.prepareScreenshots()
                // Blätter erst nach dem Drehen öffnen, sonst gehen sie dabei verloren
                let sheetDelay: Double = (ScreenshotMode.orientation ?? "none") == "none" ? 1 : 3.5
                if let name = ScreenshotMode.sheet, let s = Sheet(rawValue: name) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + sheetDelay) { sheet = s }
                }
                if ScreenshotMode.sheet == "finish" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        if let first = model.rides.first { model.finished = FinishInfo(rideId: first.id, records: [300, 1200]) }
                    }
                }
            }
    }
}
