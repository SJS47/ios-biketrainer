import SwiftUI
import UIKit
import Charts
import TrainerCore
import TrainerShared

struct StatsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let rides = model.rides
        let allTime = Records.allTime(rides)
        let curve = Records.bestCurve(rides).map { CurvePoint(seconds: $0.seconds, watts: $0.watts) }
        let weeks = Records.weeks(rides, now: Date(), count: 8, calendar: Calendar(identifier: .gregorian))
        let totalSec = rides.reduce(0) { $0 + $1.summary.timerSec }
        let totalKm = rides.reduce(0) { $0 + $1.summary.distance } / 1000

        ScrollView {
            VStack(spacing: 14) {
                Card {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("FTP").font(.caption).foregroundStyle(Theme.muted)
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text("\(model.effectiveFTP)")
                                    .font(.system(size: 44, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.accent)
                                Text("W").foregroundStyle(Theme.muted)
                            }
                            Text(model.ftpIsEstimated ? "geschätzt aus deinen besten 20 Minuten" : "von dir eingetragen")
                                .font(.caption).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(F.rides(rides.count)).font(.headline)
                            Text(F.short(totalSec)).foregroundStyle(Theme.muted)
                            Text("\(F.n(totalKm, 0)) km").foregroundStyle(Theme.muted)
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Bestwerte").font(.headline)
                        ForEach(Records.durations, id: \.self) { d in
                            HStack {
                                Text(Records.label(d)).frame(width: 60, alignment: .leading)
                                if let b = allTime[d] {
                                    Text(F.day(b.startedAt)).font(.caption).foregroundStyle(Theme.muted)
                                    Spacer()
                                    Text("\(b.watts) W").font(.headline).monospacedDigit()
                                    if model.effectiveFTP > 0 {
                                        Text("\(Int((Double(b.watts) / Double(model.effectiveFTP) * 100).rounded())) %")
                                            .font(.caption).foregroundStyle(Theme.muted).frame(width: 46, alignment: .trailing)
                                    }
                                } else {
                                    Spacer()
                                    Text("–").foregroundStyle(Theme.muted)
                                }
                            }
                        }
                    }
                }

                if curve.count >= 2 {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Leistungskurve").font(.headline)
                            Chart {
                                ForEach(curve) { p in
                                    AreaMark(x: .value("Dauer", Double(p.seconds)), y: .value("Watt", p.watts))
                                        .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                                        .interpolationMethod(.monotone)
                                    LineMark(x: .value("Dauer", Double(p.seconds)), y: .value("Watt", p.watts))
                                        .foregroundStyle(Theme.accent)
                                        .interpolationMethod(.monotone)
                                }
                                RuleMark(y: .value("FTP", model.effectiveFTP))
                                    .foregroundStyle(Theme.c2.opacity(0.7))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    .annotation(position: .top, alignment: .trailing) {
                                        Text("FTP").font(.caption2).foregroundStyle(Theme.c2)
                                    }
                            }
                            .chartXScale(type: .log)
                            .chartXAxis {
                                AxisMarks(values: [5.0, 60.0, 300.0, 1200.0, 3600.0]) { v in
                                    AxisGridLine().foregroundStyle(Theme.line)
                                    AxisValueLabel {
                                        if let s = v.as(Double.self) { Text(Records.label(Int(s))).foregroundStyle(Theme.muted) }
                                    }
                                }
                            }
                            .frame(height: 180)
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Letzte 8 Wochen").font(.headline)
                        Chart(weeks) { w in
                            BarMark(x: .value("Woche", Date(timeIntervalSince1970: TimeInterval(w.start)), unit: .weekOfYear),
                                    y: .value("Stunden", Double(w.seconds) / 3600))
                                .foregroundStyle(Theme.accent.gradient)
                                .cornerRadius(4)
                        }
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                                AxisGridLine().foregroundStyle(Theme.line)
                                AxisValueLabel(format: .dateTime.day().month(.twoDigits).locale(F.de))
                            }
                        }
                        .chartYAxisLabel("Stunden")
                        .frame(height: 150)
                        let thisWeek = weeks.last
                        Text("Diese Woche: \(F.short(thisWeek?.seconds ?? 0)), \(F.n(thisWeek?.kj ?? 0)) kcal, \(F.rides(thisWeek?.rides ?? 0))")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.bg)
        .navigationTitle("Statistik")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
    }
}

struct CurvePoint: Identifiable {
    var id: Int { seconds }
    var seconds: Int
    var watts: Int
}

struct LogView: View {
    @ObservedObject private var log = AppLog.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if log.lines.isEmpty {
                        Text("Noch keine Einträge.").foregroundStyle(Theme.muted)
                    }
                    ForEach(Array(log.lines.enumerated()), id: \.offset) { i, line in
                        Text(line)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .id(i)
                    }
                }
                .padding(12)
            }
            .onAppear { proxy.scrollTo(log.lines.count - 1, anchor: .bottom) }
        }
        .background(Theme.bg)
        .navigationTitle("Bluetooth-Protokoll")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } }
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: log.text) { Image(systemName: "square.and.arrow.up") }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { UIPasteboard.general.string = log.text } label: { Image(systemName: "doc.on.doc") }
            }
        }
    }
}
