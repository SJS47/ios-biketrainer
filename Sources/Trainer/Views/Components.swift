import SwiftUI
import Charts
import TrainerCore
import TrainerShared

// MARK: - Formatierung (deutsch)

enum F {
    static let de = Locale(identifier: "de_DE")

    static func n(_ v: Double, _ digits: Int = 0) -> String {
        v.formatted(.number.precision(.fractionLength(digits)).grouping(.never).locale(de))
    }

    static func n(_ v: Int) -> String { String(v) }

    static func clock(_ sec: Int) -> String { SharedFormat.clock(sec) }

    /// 12:05 oder 1:12 h
    static func short(_ sec: Int) -> String {
        let s = max(0, sec)
        if s >= 3600 { return String(format: "%d:%02d h", s / 3600, (s / 60) % 60) }
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func minutes(_ sec: Int) -> String { "\(Int((Double(sec) / 60).rounded())) min" }

    static func rides(_ count: Int) -> String { count == 1 ? "1 Fahrt" : "\(count) Fahrten" }

    static func date(_ unix: Int) -> String {
        Date(timeIntervalSince1970: TimeInterval(unix))
            .formatted(.dateTime.weekday(.abbreviated).day().month(.twoDigits).hour().minute().locale(de))
    }

    static func day(_ unix: Int) -> String {
        Date(timeIntervalSince1970: TimeInterval(unix)).formatted(.dateTime.day().month(.twoDigits).year().locale(de))
    }
}

// MARK: - Bausteine

struct Card<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface.opacity(0.82), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line.opacity(0.7), lineWidth: 1))
    }
}

struct MetricTile: View {
    var label: String
    var value: String
    var unit: String
    var tint: Color = Theme.text
    var large = false
    var dense = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(large ? .subheadline : .caption)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: large ? 38 : dense ? 22 : 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(unit)
                    .font(large ? .subheadline : .caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, large ? 14 : dense ? 5 : 10)
        .padding(.horizontal, 12)
        .background(Theme.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct StatGrid: View {
    var items: [(String, String)]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.0).font(.caption).foregroundStyle(Theme.muted)
                    Text(item.1).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                }
            }
        }
    }
}

struct BigButton: View {
    var title: String
    var symbol: String
    var prominent = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(prominent ? Theme.accentInk : Theme.text)
                .background(prominent ? Theme.accent : Theme.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Diagramme

struct ChartPoint: Identifiable {
    var id: Int { x }
    var x: Int
    var y: Double
    var seg: Int
}

enum ChartKind { case power, slope, hr }

/// Macht aus einer Werteliste Punkte; Lücken (nil) trennen die Linie in Abschnitte.
func chartPoints(_ values: [Double?], step: Int) -> [ChartPoint] {
    var out: [ChartPoint] = []
    var seg = 0
    var gap = false
    for (k, v) in values.enumerated() {
        guard let v else { gap = true; continue }
        if gap { seg += 1; gap = false }
        out.append(ChartPoint(x: k * step, y: v, seg: seg))
    }
    return out
}

struct MiniChart: View {
    var kind: ChartKind
    var points: [ChartPoint]
    var span: Int
    var average: Double?
    var band: HRBand?
    /// Beschriftung relativ zu „jetzt“ (Live-Fenster)
    var relativeToEnd = false

    private var color: Color {
        switch kind {
        case .power: return Theme.accent
        case .slope: return Theme.c2
        case .hr: return Theme.warn
        }
    }

    var body: some View {
        Group {
            if points.isEmpty {
                Text(kind == .hr ? "Kein Pulssignal" : kind == .slope ? "Keine Steigung (ERG-Modus)" : "Noch keine Daten")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Chart {
                    if kind == .hr, let band {
                        RectangleMark(xStart: .value("von", 0), xEnd: .value("bis", max(span, 1)),
                                      yStart: .value("unten", Double(band.lo)), yEnd: .value("oben", Double(band.hi)))
                            .foregroundStyle(Theme.ok.opacity(0.15))
                    }
                    ForEach(points) { p in
                        if kind != .hr {
                            AreaMark(x: .value("Zeit", p.x), y: .value("Wert", p.y))
                                .foregroundStyle(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(kind == .slope ? .stepEnd : .monotone)
                        }
                        LineMark(x: .value("Zeit", p.x), y: .value("Wert", p.y), series: .value("Abschnitt", p.seg))
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(kind == .slope ? .stepEnd : .monotone)
                    }
                    if let average, average > 0 {
                        RuleMark(y: .value("Schnitt", average))
                            .foregroundStyle(Theme.text.opacity(0.45))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    }
                }
                .chartXScale(domain: 0...max(span, 1))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { v in
                        AxisGridLine().foregroundStyle(Theme.line)
                        AxisValueLabel {
                            if let s = v.as(Int.self) {
                                Text(relativeToEnd ? (s >= span ? "jetzt" : "−" + F.short(span - s)) : F.short(s))
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                        AxisGridLine().foregroundStyle(Theme.line)
                        AxisValueLabel {
                            if let d = v.as(Double.self) { Text(F.n(d)).foregroundStyle(Theme.muted) }
                        }
                    }
                }
            }
        }
    }
}

/// Diagramme einer gespeicherten Fahrt.
struct RideCharts: View {
    var chart: ChartData
    var avgPower: Double
    var band: HRBand?

    var body: some View {
        let span = max(60, (chart.p.count - 1) * chart.step)
        let hr = chartPoints(chart.h.map { $0.map(Double.init) }, step: chart.step)
        VStack(alignment: .leading, spacing: 10) {
            Text("Leistung").font(.caption).foregroundStyle(Theme.muted)
            MiniChart(kind: .power, points: chartPoints(chart.p.map { Double($0) }, step: chart.step), span: span, average: avgPower)
                .frame(height: 130)
            Text("Steigung").font(.caption).foregroundStyle(Theme.muted)
            MiniChart(kind: .slope, points: chartPoints(chart.s, step: chart.step), span: span)
                .frame(height: 80)
            if !hr.isEmpty {
                Text("Puls").font(.caption).foregroundStyle(Theme.muted)
                MiniChart(kind: .hr, points: hr, span: span, band: band)
                    .frame(height: 100)
            }
        }
    }
}

// MARK: - Konfetti bei neuem Rekord

struct ConfettiView: View {
    struct Piece {
        var x: Double
        var delay: Double
        var speed: Double
        var drift: Double
        var spin: Double
        var size: Double
        var color: Color
    }

    @State private var pieces: [Piece] = []
    @State private var start = Date()
    let duration = 3.5

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSince(start)
                guard t < duration + 1 else { return }
                for p in pieces {
                    let lt = t - p.delay
                    guard lt > 0 else { continue }
                    let y = -20 + lt * p.speed * size.height / 2.2
                    guard y < size.height + 20 else { continue }
                    let x = p.x * size.width + sin(lt * 3 + p.drift) * 18
                    var c = ctx
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(lt * p.spin))
                    c.opacity = max(0, min(1, (duration + 0.8 - t)))
                    c.fill(Path(CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2)), with: .color(p.color))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            start = Date()
            let colors = [Theme.accent, Theme.ok, Theme.c2, Color(hex: 0xffc24a), Theme.warn, Theme.text]
            pieces = (0..<110).map { _ in
                Piece(x: .random(in: 0...1), delay: .random(in: 0...0.9), speed: .random(in: 0.8...1.6),
                      drift: .random(in: 0...6), spin: .random(in: -8...8), size: .random(in: 7...13),
                      color: colors.randomElement() ?? Theme.accent)
            }
        }
    }
}

// MARK: - Hinweis unten

struct ToastView: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
            .padding(.horizontal, 20)
    }
}
