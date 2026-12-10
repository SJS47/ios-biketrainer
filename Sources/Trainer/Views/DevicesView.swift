import SwiftUI
import TrainerCore
import TrainerShared

struct DevicesView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var scanning: DeviceRole?

    var body: some View {
        List {
            if let problem = model.ble.stateProblem {
                Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color(hex: 0xffc24a)) }
            }
            ForEach(DeviceRole.allCases) { role in
                Section {
                    row(role)
                } footer: {
                    Text(role.hint)
                }
            }
            Section {
                Button {
                    model.startDemo()
                    dismiss()
                } label: {
                    Label("Demo ohne Trainer starten", systemImage: "play.rectangle")
                }
                if model.demoRunning {
                    Button("Demo beenden", role: .destructive) { model.stopDemo() }
                }
            } footer: {
                Text("Verbundene Geräte verbinden sich beim nächsten Öffnen der App automatisch. „Trennen“ vergisst das Gerät.")
            }
        }
        .navigationTitle("Geräte")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        .sheet(item: $scanning, onDismiss: { model.ble.stopScan() }) { role in
            NavigationStack { ScanView(role: role) }
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }

    @ViewBuilder
    private func row(_ role: DeviceRole) -> some View {
        let st = linkStatus(role)
        HStack(spacing: 12) {
            Image(systemName: role.symbol)
                .font(.title3)
                .foregroundStyle(color(st))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(role.title).font(.headline)
                Text(detail(role, st)).font(.subheadline).foregroundStyle(Theme.muted)
            }
            Spacer()
            Circle().fill(color(st)).frame(width: 10, height: 10)
        }
        HStack {
            switch role {
            case .click:
                Button(model.clickCount > 0 ? "Weitere Seite koppeln" : "Koppeln") { startScan(role) }
                if !model.ble.clicks.isEmpty {
                    Spacer()
                    Button("Trennen", role: .destructive) { model.ble.disconnect(.click) }
                }
            case .trainer:
                if model.ble.trainer == nil {
                    Button("Verbinden") { startScan(role) }
                } else {
                    Button("Trennen", role: .destructive) { model.ble.disconnect(.trainer) }
                }
            case .hr:
                if model.ble.hr == nil {
                    Button("Verbinden") { startScan(role) }
                } else {
                    Button("Trennen", role: .destructive) { model.ble.disconnect(.hr) }
                }
            }
        }
        .buttonStyle(.borderless)
    }

    private func startScan(_ role: DeviceRole) {
        model.ble.startScan(role)
        scanning = role
    }

    private func linkStatus(_ role: DeviceRole) -> LinkStatus {
        switch role {
        case .trainer: return model.trainerStatus
        case .hr: return model.ble.hr?.status ?? .off
        case .click:
            if model.clickCount > 0 { return .on }
            return model.ble.clicks.contains { $0.status == .connecting } ? .connecting : .off
        }
    }

    private func color(_ s: LinkStatus) -> Color {
        switch s {
        case .on: return Theme.ok
        case .connecting: return Color(hex: 0xffc24a)
        case .off: return Theme.muted
        }
    }

    private func detail(_ role: DeviceRole, _ s: LinkStatus) -> String {
        switch role {
        case .trainer:
            if model.demoRunning { return "Demo, simulierte Werte" }
            if let t = model.ble.trainer { return "\(s.word) · \(t.name)" }
            return s.word
        case .hr:
            if let h = model.ble.hr { return "\(s.word) · \(h.name)" }
            return s.word
        case .click:
            let n = model.clickCount
            if n > 0 { return n == 1 ? "1 Seite verbunden" : "\(n) Seiten verbunden" }
            return s.word
        }
    }
}

/// Gerätesuche – ersetzt die Browser-Auswahl der Web-App.
struct ScanView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let role: DeviceRole

    var body: some View {
        List {
            Section {
                if model.ble.discovered.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Suche …").foregroundStyle(Theme.muted)
                    }
                }
                ForEach(model.ble.discovered) { d in
                    Button {
                        model.ble.connect(d, as: role)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.name).foregroundStyle(d.matches ? Theme.text : Theme.muted)
                                if !d.matches { Text("passt vermutlich nicht").font(.caption).foregroundStyle(Theme.muted) }
                            }
                            Spacer()
                            SignalBars(rssi: d.rssi)
                        }
                    }
                }
            } footer: {
                Text(role.hint)
            }
            Section {
                Toggle("Alle Geräte anzeigen", isOn: Binding(get: { model.ble.showAll }, set: { model.ble.showAll = $0 }))
            } footer: {
                Text("Trainer und Click tauchen in den Bluetooth-Einstellungen von iOS oft nicht auf. Das ist normal: Gekoppelt wird nur hier.")
            }
        }
        .navigationTitle("\(role.title) suchen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
    }
}

struct SignalBars: View {
    var rssi: Int

    var body: some View {
        let level = rssi > -60 ? 4 : rssi > -70 ? 3 : rssi > -80 ? 2 : 1
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(i <= level ? Theme.accent : Theme.line)
                    .frame(width: 4, height: CGFloat(4 + i * 3))
            }
        }
        .accessibilityLabel("Signal \(level) von 4")
    }
}
