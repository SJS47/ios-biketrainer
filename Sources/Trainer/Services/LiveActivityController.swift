import Foundation
import ActivityKit
import TrainerShared

/// Startet, aktualisiert und beendet die Live-Aktivität auf dem Sperrbildschirm.
final class LiveActivityController {
    private var activity: Activity<TrainerActivityAttributes>?
    private var lastState: TrainerActivityAttributes.ContentState?
    private var lastPush = Date.distantPast

    var isRunning: Bool { activity != nil }

    /// Räumt Live-Aktivitäten auf, die nach einem Absturz übrig geblieben sind.
    func cleanUpStale() {
        for a in Activity<TrainerActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func start(state: TrainerActivityAttributes.ContentState, startedAt: Date) {
        guard activity == nil else { update(state, force: true); return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            log("Live-Aktivität: in den iOS-Einstellungen für Trainer ausgeschaltet")
            return
        }
        do {
            activity = try Activity.request(attributes: TrainerActivityAttributes(startedAt: startedAt),
                                            content: ActivityContent(state: state, staleDate: nil),
                                            pushType: nil)
            lastState = state
            lastPush = Date()
            log("Live-Aktivität gestartet")
        } catch {
            log("Live-Aktivität: \(error.localizedDescription)")
        }
    }

    /// Aktualisiert höchstens alle 2 Sekunden, außer bei wichtigen Änderungen.
    func update(_ state: TrainerActivityAttributes.ContentState, force: Bool = false) {
        guard let activity else { return }
        let important = lastState.map { $0.gear != state.gear || $0.status != state.status || $0.isErg != state.isErg || $0.ergTarget != state.ergTarget } ?? true
        guard force || important || Date().timeIntervalSince(lastPush) >= 2 else { return }
        guard state != lastState else { return }
        lastState = state
        lastPush = Date()
        Task { await activity.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(120))) }
    }

    func end(final state: TrainerActivityAttributes.ContentState?) {
        guard let activity else { return }
        self.activity = nil
        lastState = nil
        let content = state.map { ActivityContent(state: $0, staleDate: nil) }
        Task { await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(15 * 60))) }
        log("Live-Aktivität beendet")
    }
}
