import WidgetKit
import SwiftUI
import ActivityKit
import TrainerShared

@main
struct TrainerWidgetBundle: WidgetBundle {
    var body: some Widget {
        TrainerLiveActivity()
    }
}

struct TrainerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TrainerActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .activityBackgroundTint(Theme.bg.opacity(0.94))
                .activitySystemActionForegroundColor(Theme.accent)
        } dynamicIsland: { context in
            let s = context.state
            let zoneColor = s.zone > 0 ? Theme.zone(s.zone) : Theme.accent
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(s.power)")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(zoneColor)
                        Text("Watt").font(.caption2).foregroundStyle(Theme.muted)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(s.isErg ? "\(s.ergTarget)" : "\(s.gear)")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.accent)
                        Text(s.isErg ? "ERG W" : "Gang").font(.caption2).foregroundStyle(Theme.muted)
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(s.status).font(.caption).foregroundStyle(Theme.muted)
                        TimerText(state: s)
                            .font(.system(.title3, design: .rounded).weight(.semibold))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Label(s.hr.map { "\($0)" } ?? "–", systemImage: "heart.fill")
                            .foregroundStyle(Theme.warn)
                        Spacer()
                        Label(s.cadence.map { "\($0)" } ?? "–", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        Text("\(SharedFormat.km(s.distanceKm)) km")
                    }
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                }
            } compactLeading: {
                Text("\(s.power)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(zoneColor)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.leading, 4)
            } compactTrailing: {
                Text(s.isErg ? "\(s.ergTarget)" : "G\(s.gear)")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.trailing, 4)
            } minimal: {
                Text("\(s.power)")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(zoneColor)
            }
            .keylineTint(zoneColor)
        }
    }
}

struct TimerText: View {
    var state: TrainerActivityAttributes.ContentState

    var body: some View {
        if let start = state.timerStart {
            Text(start, style: .timer)
                .monospacedDigit()
                .multilineTextAlignment(.center)
        } else {
            Text(SharedFormat.clock(state.elapsed))
                .monospacedDigit()
        }
    }
}

struct LockScreenView: View {
    var state: TrainerActivityAttributes.ContentState

    var body: some View {
        let zoneColor = state.zone > 0 ? Theme.zone(state.zone) : Theme.accent
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(state.power)")
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                    Text("W").font(.headline).foregroundStyle(Theme.muted)
                }
                HStack(spacing: 6) {
                    Circle().fill(zoneColor).frame(width: 8, height: 8)
                    Text(state.zone > 0 ? "Z\(state.zone) · \(Theme.zoneName(state.zone))" : state.status)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(zoneColor)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    Text(state.status).font(.caption).foregroundStyle(Theme.muted)
                    TimerText(state: state)
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: 80, alignment: .trailing)
                }
                HStack(spacing: 12) {
                    Label(state.isErg ? "\(state.ergTarget) W" : "Gang \(state.gear)", systemImage: "gearshape.2.fill")
                        .foregroundStyle(Theme.accent)
                    Label(state.hr.map { "\($0)" } ?? "–", systemImage: "heart.fill")
                        .foregroundStyle(Theme.warn)
                }
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                Text("\(SharedFormat.km(state.distanceKm)) km")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .overlay(alignment: .leading) {
            zoneColor.frame(width: 4).clipShape(Capsule()).padding(.vertical, 14)
        }
    }
}
