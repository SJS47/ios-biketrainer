import SwiftUI
import TrainerCore
import TrainerShared

struct CockpitView: View {
    @EnvironmentObject var model: AppModel
    @Binding var sheet: Sheet?
    @Binding var confirmFinish: Bool
    @Environment(\.verticalSizeClass) private var vSize
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        ZStack {
            GlowBackground(zone: model.glowZone, flash: model.zoneFlash)
            if hSize == .regular && vSize == .regular {
                tablet
            } else if vSize == .compact {
                landscape
            } else {
                portrait
            }
        }
    }

    // MARK: iPad (alles auf einen Blick, ohne Scrollen)

    private var tablet: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            VStack(spacing: 16) {
                TopBar(sheet: $sheet)
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 14) {
                            StatusBanner(sheet: $sheet)
                            ZoneBar(sheet: $sheet)
                            PowerHero(size: .large)
                            MetricsGrid(columns: 2, large: true)
                            Spacer(minLength: 0)
                        }
                        .frame(width: geo.size.width * 0.30)
                        LiveCharts(flexible: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        VStack(spacing: 14) {
                            GearPanel()
                            TerrainControl()
                            Spacer(minLength: 0)
                            RideControls(confirmFinish: $confirmFinish, stacked: true)
                        }
                        .frame(width: geo.size.width * 0.27)
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    StatusBanner(sheet: $sheet)
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 12) {
                            ZoneBar(sheet: $sheet)
                            PowerHero(size: .large)
                        }
                        .frame(maxWidth: .infinity)
                        GearPanel()
                            .frame(maxWidth: .infinity)
                    }
                    MetricsGrid(columns: 6, large: true)
                    HStack(alignment: .top, spacing: 16) {
                        LiveCharts(flexible: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxHeight: .infinity)
                    HStack(spacing: 16) {
                        TerrainControl()
                            .frame(maxWidth: 420)
                        RideControls(confirmFinish: $confirmFinish)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
    }

    // MARK: Hochformat

    private var portrait: some View {
        VStack(spacing: 0) {
            TopBar(sheet: $sheet)
                .padding(.horizontal, 16)
                .padding(.top, 4)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        StatusBanner(sheet: $sheet)
                        ZoneBar(sheet: $sheet)
                        PowerHero()
                        MetricsGrid(columns: 3)
                        GearPanel()
                        TerrainControl()
                        LiveCharts()
                            .id("charts")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    guard ScreenshotMode.isOn, ScreenshotMode.scroll == "charts" else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation { proxy.scrollTo("charts", anchor: .bottom) }
                    }
                }
            }
            RideControls(confirmFinish: $confirmFinish)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial.opacity(0.6))
        }
    }

    // MARK: Querformat (Handy am Lenker)

    private var landscape: some View {
        VStack(spacing: 4) {
            TopBar(sheet: $sheet)
                .padding(.horizontal, 12)
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 6) {
                    StatusBanner(sheet: $sheet)
                    ZoneBar(sheet: $sheet)
                    PowerHero(size: .compact)
                    MetricsGrid(columns: 3, dense: true)
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 6) {
                    GearPanel(compact: true)
                    TerrainControl()
                    RideControls(confirmFinish: $confirmFinish)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 12)
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }
}

// MARK: - Hintergrund, der in der Zonenfarbe glüht

struct GlowBackground: View {
    var zone: Int
    var flash: Int
    @State private var pulse = false
    @State private var flashOn = false

    var body: some View {
        let color = Theme.zone(zone)
        let strong = zone >= 5
        ZStack {
            Theme.bg
            RadialGradient(colors: [color.opacity(zone == 0 ? 0.10 : 0.42), .clear], center: .top, startRadius: 10, endRadius: 560)
                .scaleEffect(pulse ? (strong ? 1.18 : 1.05) : 1, anchor: .top)
            RadialGradient(colors: [color.opacity(zone == 0 ? 0.04 : 0.16), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 460)
            Theme.warn.opacity(flashOn ? 0.28 : 0)
        }
        .animation(.easeInOut(duration: 0.9), value: zone)
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { pulse = true }
        }
        .onChange(of: flash) { _, _ in
            withAnimation(.easeOut(duration: 0.12)) { flashOn = true }
            withAnimation(.easeIn(duration: 0.8).delay(0.25)) { flashOn = false }
        }
    }
}

// MARK: - Kopfzeile

struct TopBar: View {
    @EnvironmentObject var model: AppModel
    @Binding var sheet: Sheet?

    private var devicesColor: Color {
        switch model.trainerStatus {
        case .on: return Theme.ok
        case .connecting: return Color(hex: 0xffc24a)
        case .off: return Theme.muted
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(model.recording ? Theme.warn : (model.ride != nil ? Color(hex: 0xffc24a) : Theme.muted))
                    .frame(width: 9, height: 9)
                    .opacity(model.recording ? (model.elapsed % 2 == 0 ? 1 : 0.35) : 1)
                    .animation(.easeInOut(duration: 0.4), value: model.elapsed)
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.statusWord)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Text(F.clock(model.elapsed))
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            iconButton("antenna.radiowaves.left.and.right", color: devicesColor) { sheet = .devices }
            iconButton(model.settings.hrZoneOn ? "heart.circle.fill" : "heart.circle", color: model.settings.hrZoneOn ? Theme.warn : Theme.muted) { sheet = .zone }
            iconButton(model.settings.voiceOn ? "speaker.wave.2.fill" : "speaker.slash", color: model.settings.voiceOn ? Theme.text : Theme.muted) {
                model.toggleVoice()
            }
            Menu {
                Button { sheet = .rides } label: { Label("Fahrten", systemImage: "list.bullet.rectangle") }
                Button { sheet = .stats } label: { Label("Statistik und Bestwerte", systemImage: "trophy") }
                Button { sheet = .settings } label: { Label("Einstellungen", systemImage: "gearshape") }
                Button { sheet = .log } label: { Label("Bluetooth-Protokoll", systemImage: "doc.text.magnifyingglass") }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title2)
                    .foregroundStyle(Theme.text)
                    .frame(width: 38, height: 40)
            }
        }
    }

    private func iconButton(_ symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 38, height: 40)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Hinweis, wenn kein Trainer da ist

struct StatusBanner: View {
    @EnvironmentObject var model: AppModel
    @Binding var sheet: Sheet?

    var body: some View {
        if let problem = model.ble.stateProblem, !model.demoRunning {
            Card {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color(hex: 0xffc24a))
                    .font(.subheadline)
            }
        } else if model.trainerStatus == .off {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Kein Trainer verbunden").font(.headline)
                    HStack {
                        Button("Geräte verbinden") { sheet = .devices }
                            .buttonStyle(.borderedProminent)
                        Button("Demo starten") { model.startDemo() }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
    }
}

// MARK: - Pulszonen-Leiste

struct ZoneBar: View {
    @EnvironmentObject var model: AppModel
    @Binding var sheet: Sheet?

    var body: some View {
        if let band = model.hrBand {
            let st = HRZones.state(band, hr: model.heartRate)
            let color: Color = st == .high ? Theme.warn : st == .low ? Theme.c2 : st == .ok ? Theme.ok : Theme.muted
            let word: String = st == .high ? "zu hoch" : st == .low ? "zu niedrig" : st == .ok ? "in der Zone" : "kein Puls"
            Button { sheet = .zone } label: {
                HStack {
                    Text("\(band.name) · \(band.lo)–\(band.hi) bpm").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(model.heartRate.map { "\($0) · \(word)" } ?? word).font(.subheadline)
                }
                .foregroundStyle(color)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(color.opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Große Leistungsanzeige

struct PowerHero: View {
    enum Size { case compact, regular, large }

    @EnvironmentObject var model: AppModel
    var size: Size = .regular

    private var numberSize: CGFloat { size == .compact ? 62 : size == .large ? 150 : 112 }
    private var unitSize: CGFloat { size == .compact ? 20 : size == .large ? 38 : 30 }

    var body: some View {
        let zone = model.glowZone
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(model.displayPower.map(String.init) ?? "–")
                    .font(.system(size: numberSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.25), value: model.displayPower)
                    .foregroundStyle(Theme.text)
                    .shadow(color: Theme.zone(zone).opacity(zone == 0 ? 0 : 0.55), radius: 18)
                Text("W")
                    .font(.system(size: unitSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.muted)
            }
            HStack(spacing: 8) {
                if zone > 0 {
                    Text("Z\(zone) · \(Theme.zoneName(zone))")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .foregroundStyle(Theme.accentInk)
                        .background(Theme.zone(zone), in: Capsule())
                }
                Text(targetText)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, size == .compact ? 2 : 6)
    }

    private var targetText: String {
        switch model.trainerStatus {
        case .on:
            let base = model.target.map { "Trainer stellt \($0) W ein" } ?? "Warte auf Daten"
            return model.demoRunning ? base + " · Demo" : base
        case .connecting: return "Verbinde Trainer …"
        case .off: return "Trainer nicht verbunden"
        }
    }
}

// MARK: - Kennzahlen

struct MetricsGrid: View {
    @EnvironmentObject var model: AppModel
    var columns = 3
    var large = false
    /// Flache Kacheln fürs iPhone-Querformat
    var dense = false

    var body: some View {
        let hrTint: Color = model.zoneState == .high ? Theme.warn : model.zoneState == .low ? Theme.c2 : model.zoneState == .ok ? Theme.ok : Theme.text
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: dense ? 6 : 8) {
            MetricTile(label: "Tempo", value: model.liveFresh ? F.n(model.virtualSpeed * 3.6, 1) : "–", unit: "km/h", large: large, dense: dense)
            MetricTile(label: "Trittfrequenz", value: model.cadence.map(String.init) ?? "–", unit: "U/min", large: large, dense: dense)
            MetricTile(label: "Puls", value: model.heartRate.map(String.init) ?? "–", unit: "bpm", tint: hrTint, large: large, dense: dense)
            MetricTile(label: "Strecke", value: F.n(model.distanceM / 1000, 2), unit: "km", large: large, dense: dense)
            MetricTile(label: "Höhenmeter", value: F.n(model.ascent), unit: "m", large: large, dense: dense)
            MetricTile(label: "Kalorienverbrauch", value: F.n(model.kcal), unit: "kcal", large: large, dense: dense)
        }
    }
}

// MARK: - Gang, Kassette und Schalten

struct GearPanel: View {
    @EnvironmentObject var model: AppModel
    var compact = false

    var body: some View {
        let erg = model.mode == .erg
        Card {
            VStack(spacing: compact ? 8 : 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(erg ? "\(Int(model.ergTarget))" : "\(model.gear)")
                            .font(.system(size: compact ? 44 : 68, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: erg ? model.ergTarget : Double(model.gear)))
                            .animation(.snappy(duration: 0.22), value: model.shiftPulse)
                            .phaseAnimator([1.0, 1.14], trigger: model.shiftPulse) { content, scale in
                                content.scaleEffect(scale, anchor: .leading)
                            } animation: { _ in .spring(duration: 0.14, bounce: 0.4) }
                            .foregroundStyle(Theme.accent)
                        Text(erg ? "Watt im ERG-Modus" : "Gang von \(Physics.gears.count)")
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(gearInfo).font(.subheadline.weight(.medium)).monospacedDigit()
                        Text(erg ? "Plus und Minus: ±10 W" : "Plus schwerer · Minus leichter")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                }
                CassetteView(gear: model.gear, dimmed: erg, pulse: model.shiftPulse, direction: model.lastShiftDir)
                    .frame(height: compact ? 42 : 78)
                HStack(spacing: 10) {
                    shiftButton(title: erg ? "−10 W" : "Leichter", symbol: "minus") { model.shiftDown() }
                    shiftButton(title: erg ? "+10 W" : "Schwerer", symbol: "plus") { model.shiftUp() }
                }
            }
        }
    }

    private var gearInfo: String {
        if model.mode == .erg { return "Ziel \(Int(model.ergTarget)) W" }
        let r = Physics.ratio(gear: model.gear)
        let cogs = Int((model.settings.chainring / r).rounded())
        return "\(F.n(r, 2)) · wie \(Int(model.settings.chainring)) × \(cogs)"
    }

    private func shiftButton(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.title3.weight(.bold))
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 42 : 56)
            .foregroundStyle(Theme.text)
            .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Die 24 virtuellen Ritzel; der aktuelle Gang leuchtet, die „Kette“ springt mit.
struct CassetteView: View {
    var gear: Int
    var dimmed: Bool
    var pulse: Int
    var direction: Int

    var body: some View {
        GeometryReader { geo in
            let n = Physics.gears.count
            let spacing: CGFloat = 3
            let w = max(4, (geo.size.width - spacing * CGFloat(n - 1)) / CGFloat(n))
            let cogArea = geo.size.height - 12
            ZStack(alignment: .bottomLeading) {
                HStack(alignment: .center, spacing: spacing) {
                    ForEach(1...n, id: \.self) { g in
                        let rel = CGFloat(Physics.gears[0] / Physics.gears[g - 1])
                        let active = g == gear
                        RoundedRectangle(cornerRadius: w / 2, style: .continuous)
                            .fill(active ? Theme.accent : (g < gear ? Theme.accent.opacity(0.32) : Theme.surface2))
                            .frame(width: w, height: max(8, cogArea * (0.22 + 0.78 * rel)))
                            .shadow(color: active ? Theme.accent.opacity(0.85) : .clear, radius: active ? 9 : 0)
                            .scaleEffect(active ? 1.12 : 1)
                    }
                }
                .frame(height: cogArea)
                .frame(maxHeight: .infinity, alignment: .top)
                Capsule()
                    .fill(Theme.line)
                    .frame(height: 3)
                    .offset(y: -2)
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: w + 10, height: 6)
                    .offset(x: CGFloat(gear - 1) * (w + spacing) - 5, y: -0.5)
                    .shadow(color: Theme.accent.opacity(0.9), radius: 6)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.62), value: gear)
        .opacity(dimmed ? 0.25 : 1)
        .accessibilityLabel("Gang \(gear) von \(Physics.gears.count)")
    }
}

// MARK: - Modus und Steigung / ERG-Ziel

struct TerrainControl: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let erg = model.mode == .erg
        Card(padding: 12) {
            HStack(spacing: 12) {
                Picker("Modus", selection: Binding(get: { model.mode }, set: { model.setMode($0) })) {
                    Text("Gänge").tag(TrainerMode.gears)
                    Text("ERG").tag(TrainerMode.erg)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 170)
                Spacer(minLength: 4)
                Button { model.step(-1) } label: { stepIcon("minus") }.buttonStyle(.plain)
                VStack(spacing: 0) {
                    Text(erg ? "\(Int(model.ergTarget))" : F.n(model.slope, 1))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(erg ? "Ziel W" : "Steigung %").font(.caption2).foregroundStyle(Theme.muted)
                }
                .frame(minWidth: 64)
                Button { model.step(1) } label: { stepIcon("plus") }.buttonStyle(.plain)
            }
        }
    }

    private func stepIcon(_ s: String) -> some View {
        Image(systemName: s)
            .font(.headline)
            .frame(width: 40, height: 40)
            .background(Theme.surface2, in: Circle())
    }
}

// MARK: - Start, Pause, Runde, Beenden

struct RideControls: View {
    @EnvironmentObject var model: AppModel
    @Binding var confirmFinish: Bool
    /// Untereinander statt nebeneinander (schmale Spalte auf dem iPad)
    var stacked = false

    var body: some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            let title: String = model.ride == nil ? "Fahrt starten" : (model.ride?.paused == true ? "Weiterfahren" : "Pause")
            let symbol: String = model.recording ? "pause.fill" : "play.fill"
            BigButton(title: title, symbol: symbol, prominent: !model.recording) { model.startOrPause() }
            if model.recording {
                BigButton(title: "Runde", symbol: "flag.checkered") { model.lap() }
                    .frame(maxWidth: stacked ? .infinity : 120)
            }
            if model.ride != nil {
                BigButton(title: "Ende", symbol: "stop.fill") { confirmFinish = true }
                    .frame(maxWidth: stacked ? .infinity : 110)
            }
        }
    }
}
