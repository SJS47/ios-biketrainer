import SwiftUI
import TrainerCore
import TrainerShared

/// Live-Diagramme im Cockpit: Leistung, Steigung, Puls.
struct LiveCharts: View {
    @EnvironmentObject var model: AppModel
    /// Diagramme füllen den verfügbaren Platz (iPad)
    var flexible = false

    var body: some View {
        let src = model.chartSamples
        let win = model.settings.chartWindow
        let start = win > 0 && src.count > win ? src.count - win : 0
        let p = Downsample.condense(src, start: start, key: .power, maxPoints: 240, smooth: 5)
        let s = Downsample.condense(src, start: start, key: .slope, maxPoints: 240, smooth: 1)
        let h = Downsample.condense(src, start: start, key: .hr, maxPoints: 240, smooth: 1)
        let span = win > 0 ? win : max(60, (p.values.count - 1) * p.step)
        let offset = win > 0 ? max(0, win - (p.values.count - 1) * p.step) : 0
        let n = src.count - start
        let avg = n > 0 ? Double(src[start...].reduce(0) { $0 + $1.p }) / Double(n) : 0
        let hrPoints = chartPoints(h.values, step: p.step).map { ChartPoint(x: $0.x + offset, y: $0.y, seg: $0.seg) }

        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Verlauf").font(.headline)
                    Spacer()
                    Picker("Zeitraum", selection: $model.settings.chartWindow) {
                        Text("5 min").tag(300)
                        Text("15 min").tag(900)
                        Text("Alles").tag(0)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 200)
                }
                header("Leistung", value: model.displayPower.map { "\($0) W" } ?? "–", extra: avg > 0 ? "Ø \(F.n(avg)) W" : nil)
                MiniChart(kind: .power, points: shift(chartPoints(p.values, step: p.step), offset), span: span, average: avg, relativeToEnd: win > 0)
                    .frame(minHeight: flexible ? 160 : 120, maxHeight: flexible ? .infinity : 120)
                header("Steigung", value: model.mode == .erg ? "ERG" : "\(F.n(model.slope, 1)) %", extra: nil)
                MiniChart(kind: .slope, points: shift(chartPoints(s.values, step: p.step), offset), span: span, relativeToEnd: win > 0)
                    .frame(minHeight: flexible ? 90 : 70, maxHeight: flexible ? 200 : 70)
                if !hrPoints.isEmpty || model.hrBand != nil {
                    header("Puls", value: model.heartRate.map { "\($0) bpm" } ?? "–", extra: nil)
                    MiniChart(kind: .hr, points: hrPoints, span: span, band: model.hrBand, relativeToEnd: win > 0)
                        .frame(minHeight: flexible ? 110 : 90, maxHeight: flexible ? 260 : 90)
                }
            }
            .frame(maxHeight: flexible ? .infinity : nil, alignment: .top)
        }
    }

    private func shift(_ pts: [ChartPoint], _ by: Int) -> [ChartPoint] {
        by == 0 ? pts : pts.map { ChartPoint(x: $0.x + by, y: $0.y, seg: $0.seg) }
    }

    private func header(_ title: String, value: String, extra: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.caption).foregroundStyle(Theme.muted)
            Spacer()
            if let extra { Text(extra).font(.caption).foregroundStyle(Theme.muted) }
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }
}
