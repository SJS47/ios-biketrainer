import SwiftUI
import TrainerCore
import TrainerShared

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var testing = false
    @State private var testResult: (ok: Bool, message: String)?

    var body: some View {
        Form {
            Section {
                number("Gewicht mit Rad", value: $model.settings.mass, unit: "kg")
                number("Kettenblatt", value: $model.settings.chainring, unit: "Zähne", digits: 0)
                number("Ritzel (Zwift Cog: 14)", value: $model.settings.cog, unit: "Zähne", digits: 0)
                number("Höchstleistung", value: $model.settings.maxPower, unit: "W", digits: 0)
                number("FTP (0 = schätzen)", value: $model.settings.ftp, unit: "W", digits: 0)
                if model.ftpIsEstimated {
                    Text("Geschätzte FTP: \(model.effectiveFTP) W (95 % deiner besten 20 Minuten der letzten 90 Tage, sonst 200 W)")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
            } header: { Text("Fahrer und Rad") } footer: {
                Text("Kettenblatt und Ritzel bestimmen, wie schnell du virtuell fährst. Wirkt das Tempo falsch, prüf diese Werte.")
            }

            Section("Luft- und Rollwiderstand") {
                number("CdA", value: $model.settings.cda, unit: "m²", digits: 2)
                number("Rollwiderstand Crr", value: $model.settings.crr, unit: "", digits: 4)
            }

            Section {
                Picker("Leichter schalten mit", selection: $model.settings.downButtons) {
                    ForEach(DownButtons.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle("Haptik beim Schalten", isOn: $model.settings.haptics)
                Toggle("Klick-Ton beim Schalten", isOn: $model.settings.clickSound)
                HStack {
                    Text("Rundentaste am Click")
                    Spacer()
                    Text(model.settings.lapMask == 0 ? "keine" : ZwiftButtons(rawValue: model.settings.lapMask).label)
                        .foregroundStyle(Theme.muted)
                }
                if model.learningLap {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Drück jetzt die gewünschte Taste am Click …")
                    }
                    Button("Abbrechen") { model.learningLap = false }
                } else {
                    Button("Rundentaste festlegen") { model.learningLap = true }
                        .disabled(model.clickCount == 0)
                    if model.settings.lapMask != 0 {
                        Button("Rundentaste entfernen", role: .destructive) { model.settings.lapMask = 0 }
                    }
                }
            } header: { Text("Schalten") } footer: {
                Text("Plus schaltet schwerer. Y und Z ändern die Steigung, außer eine davon ist die Rundentaste. Gedrückt halten schaltet nach knapp einer Sekunde weiter.")
            }

            Section {
                Picker("Hintergrund leuchtet nach", selection: $model.settings.glow) {
                    ForEach(GlowSource.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle("Bildschirm bleibt an", isOn: $model.settings.keepAwake)
                Toggle("Live-Aktivität auf dem Sperrbildschirm", isOn: $model.settings.liveActivity)
            } header: { Text("Cockpit") } footer: {
                Text("Leistungszonen beziehen sich auf die FTP. Die Live-Aktivität lässt sich auch in den iOS-Einstellungen unter Trainer abschalten.")
            }

            Section {
                Toggle("Automatisch starten, wenn ich trete", isOn: $model.settings.autoStart)
                Toggle("Automatisch pausieren, wenn ich aufhöre", isOn: $model.settings.autoPause)
            } header: { Text("Automatik") } footer: {
                Text("Auto-Pause nach 5 Sekunden ohne Treten, weiter nach 2 Sekunden Treten. Eine von Hand gedrückte Pause bleibt, bis du weiterfährst.")
            }

            Section {
                Toggle("Sprach-Coach", isOn: $model.settings.voiceOn)
                if model.settings.voiceOn {
                    Picker("Zwischenstand", selection: $model.settings.voiceEvery) {
                        Text("Aus").tag(0)
                        Text("alle 5 min").tag(5)
                        Text("alle 10 min").tag(10)
                        Text("alle 15 min").tag(15)
                        Text("alle 30 min").tag(30)
                    }
                    Toggle("Pulszone ansagen", isOn: $model.settings.voiceZone)
                    Toggle("Runden ansagen", isOn: $model.settings.voiceLaps)
                    Toggle("Neue Rekorde ansagen", isOn: $model.settings.voiceRecords)
                    Toggle("Auto-Pause ansagen", isOn: $model.settings.voicePause)
                    Button("Probe hören") { model.audio.say("So klinge ich. Schnitt 210 Watt, Puls 142.") }
                }
            } header: { Text("Sprach-Coach") } footer: {
                Text("Ansagen kommen auch bei Stumm-Schalter und machen Musik kurz leiser. Abschalten geht auch über den Lautsprecher oben im Cockpit.")
            }

            Section {
                TextField("https://dein-pi.tailnet.ts.net", text: $model.settings.haUrl)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Langlebiger Zugriffstoken", text: $model.haToken)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle("Nach der Fahrt automatisch hochladen", isOn: $model.settings.autoUpload)
                Button {
                    testing = true
                    testResult = nil
                    Task {
                        let r = await model.testHomeAssistant()
                        testResult = r
                        testing = false
                    }
                } label: {
                    HStack {
                        Text("Verbindung testen")
                        if testing { Spacer(); ProgressView() }
                    }
                }
                .disabled(testing)
                if let r = testResult {
                    Label(r.message, systemImage: r.ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(r.ok ? Theme.ok : Theme.warn)
                        .font(.subheadline)
                }
            } header: { Text("Home Assistant und Garmin Connect") } footer: {
                Text("Adresse deines Home Assistant mit https, z. B. die Tailscale-Adresse. Der Token liegt nur im Schlüsselbund dieses iPhones.")
            }

            Section {
                NavigationLink("Pulszone") { ZoneSettingsView() }
                NavigationLink("Bluetooth-Protokoll") { LogView() }
            }

            Section {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
                LabeledContent("Gespeicherte Fahrten", value: "\(model.rides.count)")
            }
        }
        .navigationTitle("Einstellungen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        .scrollDismissesKeyboard(.interactively)
    }

    private func number(_ label: String, value: Binding<Double>, unit: String, digits: Int = 1) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField(label, value: value, format: .number.precision(.fractionLength(0...digits)).locale(F.de))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            if !unit.isEmpty {
                Text(unit).foregroundStyle(Theme.muted).frame(minWidth: 34, alignment: .leading)
            }
        }
    }
}

struct ZoneSettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                Toggle("Pulszonen-Training", isOn: $model.settings.hrZoneOn)
                Stepper("Maximaler Puls: \(model.settings.hrMax)", value: $model.settings.hrMax, in: 120...230)
                Picker("Zone", selection: $model.settings.hrZone) {
                    ForEach(HRZoneChoice.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                if model.settings.hrZone == .custom {
                    Stepper("Untere Grenze: \(model.settings.hrLo)", value: $model.settings.hrLo, in: 60...220)
                    Stepper("Obere Grenze: \(model.settings.hrHi)", value: $model.settings.hrHi, in: 60...230)
                }
                if let b = HRZones.band(enabled: true, choice: model.settings.hrZone, hrMax: model.settings.hrMax,
                                        lo: model.settings.hrLo, hi: model.settings.hrHi) {
                    LabeledContent(b.name, value: "\(b.lo) bis \(b.hi) bpm")
                }
            }

            Section {
                Stepper("Warnen nach \(model.settings.hrDelay) s", value: $model.settings.hrDelay, in: 0...120, step: 5)
                Stepper("Wiederholen alle \(model.settings.hrRepeat) s", value: $model.settings.hrRepeat, in: 5...300, step: 5)
                Toggle("Warnton", isOn: $model.settings.hrAlertSound)
                Toggle("Haptik", isOn: $model.settings.hrAlertHaptic)
                Toggle("Sprachansage", isOn: $model.settings.voiceZone)
                Button("Warnung testen") {
                    model.fireAlert(true, test: true)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { model.fireAlert(false, test: true) }
                }
            } header: { Text("Warnung") } footer: {
                Text("Gewarnt wird nur während einer Aufzeichnung. Die Haptik spürst du nur bei eingeschaltetem Bildschirm, Ton und Ansage kommen auch bei gesperrtem iPhone.")
            }
        }
        .navigationTitle("Pulszone")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
    }
}
