import Foundation
import Combine
import UIKit
import TrainerCore
import TrainerShared

enum ClickAction: Equatable {
    case shiftUp, shiftDown, stepUp, stepDown, lap
    var repeats: Bool { self != .lap }
}

struct LiveData {
    var power: Int?
    var cadence: Double?
    var speedKmh: Double?
    var hrTrainer: Int?
    var ts = Date.distantPast
}

struct FinishInfo: Identifiable {
    var id: String { rideId }
    var rideId: String
    var records: [Int]
}

/// Simulierter Trainer zum Ausprobieren ohne Hardware.
final class DemoTrainer {
    var target = 120.0
    private var cad = 0.0
    private var power = 0.0
    private var hr = 125.0
    private var timer: Timer?
    weak var model: AppModel?

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.step() }
        log("Demo-Trainer gestartet: alle Werte sind simuliert")
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func step() {
        guard let model else { return }
        let t = Date().timeIntervalSince1970
        let want = 86 + 7 * sin(t / 23) + Double.random(in: -1.5...1.5)
        cad += (want - cad) * 0.2
        let s = model.settings
        let speed = (cad / 60) * (s.chainring / max(1, s.cog)) * Physics.wheel * 3.6
        power += (target - power) * 0.3
        hr += ((100 + power * 0.2 + 4 * sin(t / 40)) - hr) * 0.02
        model.onTrainerData(FTMS.BikeData(speedKmh: speed, cadence: cad.rounded(),
                                          power: max(0, Int(power + Double.random(in: -5...5))), hr: Int(hr.rounded())))
    }
}

final class AppModel: ObservableObject {
    // MARK: Zustand

    @Published var settings: AppSettings {
        didSet { settingsChanged(from: oldValue) }
    }
    @Published var haToken: String {
        didSet { if haToken != oldValue { Keychain.write("token", haToken) } }
    }
    @Published private(set) var mode: TrainerMode = .gears
    @Published private(set) var gear: Int
    @Published private(set) var slope: Double = 0
    @Published private(set) var ergTarget: Double = 150
    @Published private(set) var target: Int?
    @Published private(set) var live = LiveData()
    @Published private(set) var hrStrapBpm: Int?
    @Published private(set) var ride: Ride?
    @Published private(set) var rides: [SavedRide] = []
    @Published private(set) var hist: [Sample] = []
    @Published private(set) var zoneState: ZoneState = .off
    @Published private(set) var zoneFlash = 0
    @Published private(set) var uploading: Set<String> = []
    @Published private(set) var demoRunning = false
    @Published private(set) var shiftPulse = 0
    @Published private(set) var lastShiftDir = 0
    @Published var finished: FinishInfo?
    @Published var pendingResume: Ride?
    @Published var toast: String?
    @Published var learningLap = false

    let ble = BLEManager()
    let store = RideStore()
    let haptics = Haptics()
    let audio = AudioCoach()
    let activity = LiveActivityController()

    private var demo: DemoTrainer?
    private var hrStrapAt = Date.distantPast
    private var powerHist: [(Date, Int)] = []
    private var autoLogic = AutoPauseLogic()
    private var alarm = ZoneAlarm()
    private var shiftGuard = ShiftGuard()
    private var timer: Timer?
    private var lastBeat = Date.distantPast
    private var lastVoiceMinute = 0
    private var energyKj = 0.0
    private var ascentM = 0.0
    private var toastWork: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()
    private var idleDisabled = false

    // MARK: Start

    init() {
        settings = AppSettings.load()
        haToken = Keychain.read("token") ?? ""
        let g = UserDefaults.standard.integer(forKey: "trainer.gear")
        gear = (1...Physics.gears.count).contains(g) ? g : 10
        haptics.enabled = settings.haptics
        rides = store.loadAll()
        // Im Vorführmodus keine Rückfrage zur unterbrochenen Fahrt: Die Meldung würde
        // das Blatt verdrängen, das für das Bildschirmfoto geöffnet werden soll.
        pendingResume = ScreenshotMode.isOn ? nil : store.loadCurrent()
        ble.model = self
        ble.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        activity.cleanUpStale()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.beat() }
        haptics.prepare()
        log("App gestartet, \(rides.count) gespeicherte Fahrten")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.retryPendingUploads() }
    }

    private func settingsChanged(from old: AppSettings) {
        settings.save()
        haptics.enabled = settings.haptics
        if settings.maxPower != old.maxPower { ble.trainer?.updateMaxPower(settings.maxPower) }
        if settings.hrBand != old.hrBand { alarm.reset() }
        if settings.liveActivity != old.liveActivity {
            if settings.liveActivity, ride != nil { activity.start(state: activityState(), startedAt: rideStartDate) }
            if !settings.liveActivity { activity.end(final: nil) }
        }
        control()
        updateIdleTimer()
    }

    // MARK: Abgeleitete Werte

    var liveFresh: Bool { Date().timeIntervalSince(live.ts) < 3 }

    /// Leistung als 3-Sekunden-Schnitt für die Anzeige
    var displayPower: Int? {
        guard liveFresh, !powerHist.isEmpty else { return nil }
        return Int((Double(powerHist.reduce(0) { $0 + $1.1 }) / Double(powerHist.count)).rounded())
    }

    var instantPower: Int { liveFresh ? (live.power ?? 0) : 0 }
    var cadence: Int? { liveFresh ? live.cadence.map { Int($0.rounded()) } : nil }

    var heartRate: Int? {
        if Date().timeIntervalSince(hrStrapAt) < 5, let b = hrStrapBpm { return b }
        if liveFresh, let h = live.hrTrainer { return h }
        return nil
    }

    var virtualSpeed: Double {
        guard liveFresh else { return 0 }
        return Physics.virtualSpeed(speedKmh: live.speedKmh, cadence: live.cadence, gear: gear, setup: settings.setup)
    }

    var elapsed: Int { ride?.samples.count ?? 0 }
    var distanceM: Double { ride?.d ?? 0 }
    var ascent: Double { ascentM }
    var kcal: Double { energyKj }
    var recording: Bool { ride != nil && ride?.paused == false }
    var rideStartDate: Date { Date(timeIntervalSince1970: TimeInterval(ride?.startedAt ?? Int(Date().timeIntervalSince1970))) }

    var trainerStatus: LinkStatus { demoRunning ? .on : (ble.trainer?.status ?? .off) }
    var trainerConnected: Bool { trainerStatus == .on }
    var clickCount: Int { ble.clicks.filter { $0.status == .on }.count }

    var effectiveFTP: Int {
        if settings.ftp > 0 { return Int(settings.ftp) }
        return Records.estimatedFTP(rides, now: Int(Date().timeIntervalSince1970)) ?? 200
    }

    var ftpIsEstimated: Bool { settings.ftp <= 0 }

    /// Zone für Farbe und Glühen (0 = keine)
    var glowZone: Int {
        switch settings.glow {
        case .power: return IntensityZones.power(Double(displayPower ?? 0), ftp: Double(effectiveFTP))
        case .hr: return IntensityZones.heartRate(heartRate, hrMax: settings.hrMax)
        case .off: return 0
        }
    }

    var statusWord: String {
        guard let ride else { return "Bereit" }
        switch ride.pause {
        case .auto?: return "Auto-Pause"
        case .manual?: return "Pause"
        case nil: return "Aufnahme"
        }
    }

    var chartSamples: [Sample] { ride?.samples ?? hist }

    // MARK: Herzschlag (jede Sekunde; läuft auch im Hintergrund über die Trainerdaten)

    func beat() {
        let now = Date()
        guard now.timeIntervalSince(lastBeat) >= 0.95 else { return }
        lastBeat = now
        control()
        automation(now)
        record(now)
        histTick(now)
        zoneTick(now)
        voiceTick()
        updateActivity()
        updateIdleTimer()
    }

    // MARK: Gerätedaten

    func onTrainerData(_ d: FTMS.BikeData) {
        var l = live
        if let p = d.power {
            l.power = max(0, p)
            powerHist.append((Date(), max(0, p)))
        }
        if let c = d.cadence { l.cadence = c }
        if let s = d.speedKmh { l.speedKmh = l.speedKmh.map { $0 * 0.5 + s * 0.5 } ?? s }
        if let h = d.hr, h > 0 { l.hrTrainer = h }
        l.ts = Date()
        live = l
        let cut = Date().addingTimeInterval(-3)
        powerHist.removeAll { $0.0 < cut }
        beat()
    }

    func onHeartRate(_ bpm: Int) {
        hrStrapBpm = bpm
        hrStrapAt = Date()
    }

    func trainerReady() {
        showToast("Trainer verbunden.")
        control()
    }

    func devicesChanged() {
        objectWillChange.send()
        updateIdleTimer()
    }

    func startDemo() {
        ble.disconnect(.trainer)
        demo?.stop()
        let d = DemoTrainer()
        d.model = self
        demo = d
        d.start()
        demoRunning = true
        control()
    }

    func stopDemo() {
        demo?.stop()
        demo = nil
        demoRunning = false
    }

    // MARK: Steuerung

    func control() {
        guard trainerConnected else { target = nil; return }
        let w = Physics.targetPower(mode: mode, ergTarget: ergTarget, speed: virtualSpeed, slopePct: slope, setup: settings.setup)
        target = w
        if let demo { demo.target = Double(w); return }
        guard let t = ble.trainer, t.status == .on else { return }
        if !t.supportsPower && t.supportsSim {
            t.setSimGrade(Physics.simGrade(mode: mode, gear: gear, slopePct: slope, setup: settings.setup))
        } else {
            t.setTargetPower(w)
        }
    }

    func shiftUp() {
        guard shiftGuard.allow(1, now: ProcessInfo.processInfo.systemUptime) else {
            log("Schalten hoch: doppeltes Signal ignoriert")
            return
        }
        log("Schalten hoch")
        if mode == .erg { step(2) } else { setGear(gear + 1, dir: 1) }
    }

    func shiftDown() {
        guard shiftGuard.allow(-1, now: ProcessInfo.processInfo.systemUptime) else {
            log("Schalten runter: doppeltes Signal ignoriert")
            return
        }
        log("Schalten runter")
        if mode == .erg { step(-2) } else { setGear(gear - 1, dir: -1) }
    }

    private func setGear(_ g: Int, dir: Int) {
        let n = min(max(1, g), Physics.gears.count)
        guard n != gear else { haptics.endStop(); return }
        gear = n
        lastShiftDir = dir
        shiftPulse += 1
        UserDefaults.standard.set(n, forKey: "trainer.gear")
        if dir > 0 { haptics.shiftUp() } else { haptics.shiftDown() }
        if settings.clickSound { audio.play(dir > 0 ? .shiftUp : .shiftDown) }
        control()
        updateActivity()
    }

    func step(_ dir: Int) {
        if mode == .erg {
            ergTarget = max(0, min(settings.maxPower, ergTarget + Double(dir) * 5))
            lastShiftDir = dir
            shiftPulse += 1
        } else {
            slope = (max(-10, min(20, slope + Double(dir) * 0.5)) * 10).rounded() / 10
        }
        haptics.tick()
        control()
        updateActivity()
    }

    func setMode(_ m: TrainerMode) {
        guard m != mode else { return }
        mode = m
        if m == .erg {
            let t = Double(target ?? 0)
            let rounded = (t / 5).rounded() * 5
            ergTarget = rounded > 0 ? rounded : 150
        }
        haptics.tick()
        control()
        updateActivity()
    }

    // MARK: Zwift Click

    /// Frisch gedrückte Tasten. Lernt bei Bedarf die Rundentaste.
    func handleClickPress(_ fresh: ZwiftButtons) -> ClickAction? {
        guard !fresh.isEmpty else { return nil }
        if learningLap {
            let shifting = ZwiftButtons.plus.union(settings.downMask)
            if !fresh.intersection(shifting).isEmpty {
                showToast("Diese Taste schaltet schon. Drück eine andere.")
                return nil
            }
            settings.lapMask = fresh.rawValue
            learningLap = false
            haptics.success()
            showToast("Rundentaste: \(fresh.label)")
            return nil
        }
        return clickAction(for: fresh)
    }

    func clickAction(for mask: ZwiftButtons) -> ClickAction? {
        guard !mask.isEmpty else { return nil }
        if settings.lapMask != 0, !mask.intersection(ZwiftButtons(rawValue: settings.lapMask)).isEmpty { return .lap }
        if mask.contains(.plus) { return .shiftUp }
        if !mask.intersection(settings.downMask).isEmpty { return .shiftDown }
        if mask.contains(.y) { return .stepUp }
        if mask.contains(.z) { return .stepDown }
        return nil
    }

    func perform(_ a: ClickAction) {
        switch a {
        case .shiftUp: shiftUp()
        case .shiftDown: shiftDown()
        case .stepUp: step(1)
        case .stepDown: step(-1)
        case .lap: lap()
        }
    }

    // MARK: Aufzeichnung

    private var nowInt: Int { Int(Date().timeIntervalSince1970) }

    func startOrPause() {
        guard let r = ride else { startRide(); return }
        if r.paused { resumeRide() } else { pauseRide(.manual) }
    }

    func startRide(auto: Bool = false) {
        guard ride == nil else { return }
        ride = Ride(now: nowInt)
        log(auto ? "Aufnahme automatisch gestartet" : "Aufnahme gestartet")
        energyKj = 0
        ascentM = 0
        lastVoiceMinute = 0
        store.saveCurrent(ride)
        showToast(auto ? "Aufnahme automatisch gestartet." : "Aufnahme läuft.")
        if settings.voiceOn { audio.say(auto ? "Los geht's, die Aufnahme läuft." : "Aufnahme läuft.") }
        if settings.liveActivity { activity.start(state: activityState(), startedAt: rideStartDate) }
        updateIdleTimer()
    }

    func pauseRide(_ kind: PauseKind) {
        guard var r = ride, !r.paused else { return }
        Recorder.pause(&r, now: nowInt, kind: kind)
        ride = r
        store.saveCurrent(r)
        log(kind == .auto ? "Auto-Pause" : "Pause")
        if kind == .auto && settings.voiceOn && settings.voicePause { audio.say("Pause.") }
        updateActivity(force: true)
    }

    func resumeRide() {
        guard var r = ride, r.paused else { return }
        let wasAuto = r.pause == .auto
        Recorder.resume(&r, now: nowInt)
        ride = r
        store.saveCurrent(r)
        log(wasAuto ? "Weiter nach Auto-Pause" : "Weiter")
        if wasAuto && settings.voiceOn && settings.voicePause { audio.say("Weiter geht's.") }
        updateActivity(force: true)
    }

    func lap() {
        guard var r = ride, !r.paused else {
            showToast("Runden gibt es nur während der Aufnahme.")
            return
        }
        let now = nowInt
        let prevStart = r.lapStarts.last ?? r.startedAt
        guard Recorder.lap(&r, now: now) else {
            showToast("Diese Runde ist noch leer.")
            return
        }
        ride = r
        store.saveCurrent(r)
        let done = r.samples.filter { $0.t >= prevStart && $0.t < now }
        let s = Summary.summarize(done)
        haptics.success()
        showToast("Runde \(r.lapStarts.count + 1) gestartet")
        log("Runde \(r.lapStarts.count) beendet: \(s.timerSec) s, Ø \(Int(s.avgPower.rounded())) W")
        if settings.voiceOn && settings.voiceLaps {
            audio.say("Runde \(r.lapStarts.count) beendet. \(Speech.duration(s.timerSec)), Schnitt \(Int(s.avgPower.rounded())) Watt.")
        }
    }

    private func record(_ now: Date) {
        guard var r = ride, !r.paused else { return }
        let prevAlt = r.alt
        let added = Recorder.tick(&r, now: Int(now.timeIntervalSince1970), power: instantPower, cadence: cadence, hr: heartRate,
                                  speed: virtualSpeed, mode: mode, slope: slope)
        guard added, let s = r.samples.last else { return }
        energyKj += Double(s.p) / 1000
        if s.alt > prevAlt { ascentM += s.alt - prevAlt }
        ride = r
        if r.samples.count % 15 == 0 { store.saveCurrent(r) }
    }

    private func automation(_ now: Date) {
        guard trainerConnected else { return }
        let state: AutoPauseLogic.RideState
        if let r = ride {
            state = r.pause == .auto ? .autoPaused : r.pause == .manual ? .manualPaused : .recording
        } else {
            state = .none
        }
        let pedaling = liveFresh && AutoPauseLogic.isPedaling(cadence: live.cadence, power: live.power)
        guard let action = autoLogic.update(now: now.timeIntervalSince1970, pedaling: pedaling, state: state,
                                            autoStart: settings.autoStart, autoPause: settings.autoPause) else { return }
        switch action {
        case .start: startRide(auto: true)
        case .pause: pauseRide(.auto)
        case .resume: resumeRide()
        }
    }

    private func histTick(_ now: Date) {
        guard ride == nil, liveFresh else { return }
        hist.append(Sample(t: Int(now.timeIntervalSince1970), p: instantPower, c: cadence, hr: heartRate, v: virtualSpeed,
                           d: 0, alt: 0, sl: mode == .gears ? slope : nil))
        if hist.count > 1800 { hist.removeFirst(hist.count - 1800) }
    }

    func finishRide() {
        guard let r = ride else { return }
        guard !r.samples.isEmpty else {
            ride = nil
            store.saveCurrent(nil)
            activity.end(final: nil)
            showToast("Keine Daten aufgezeichnet, nichts gespeichert.")
            return
        }
        do {
            let previous = rides
            let (saved, fit) = try Recorder.finish(r, band: settings.hrBand, timeZone: .current)
            try store.save(saved, fit: fit)
            rides.insert(saved, at: 0)
            let finalState = activityState(finishedSummary: saved.summary)
            ride = nil
            store.saveCurrent(nil)
            activity.end(final: finalState)
            let records = Records.newRecords(saved.bests, previous: previous)
            finished = FinishInfo(rideId: saved.id, records: records)
            log("Fahrt gespeichert: \(saved.name), \(saved.summary.timerSec) s")
            if !records.isEmpty {
                audio.play(.record)
                haptics.success()
                if settings.voiceOn && settings.voiceRecords {
                    let parts = records.compactMap { d in saved.bests[d].map { "\(Speech.duration(d)) mit \($0) Watt" } }
                    audio.say((records.count == 1 ? "Neuer Rekord: " : "Neue Rekorde: ") + parts.joined(separator: ", und ") + ".")
                }
            }
            if settings.autoUpload && !haToken.isEmpty && !settings.haUrl.isEmpty {
                Task { await self.upload(saved.id) }
            }
        } catch {
            showToast("FIT-Datei konnte nicht erstellt werden: \(error.localizedDescription)")
        }
        updateIdleTimer()
    }

    func discardRide() {
        ride = nil
        store.saveCurrent(nil)
        activity.end(final: nil)
        updateIdleTimer()
    }

    func resumePending(finish: Bool) {
        guard let r = pendingResume else { return }
        pendingResume = nil
        ride = r
        energyKj = r.samples.reduce(0) { $0 + Double($1.p) } / 1000
        ascentM = Summary.summarize(r.samples).ascent
        lastVoiceMinute = r.samples.count / 60
        if finish { finishRide() } else { showToast("Fahrt pausiert. Weiterfahren startet die Aufnahme.") }
    }

    func discardPending() {
        pendingResume = nil
        store.saveCurrent(nil)
    }

    // MARK: Fahrten und Upload

    func savedRide(_ id: String) -> SavedRide? { rides.first { $0.id == id } }

    func delete(_ ride: SavedRide) {
        store.delete(ride)
        rides.removeAll { $0.id == ride.id }
    }

    @MainActor
    func upload(_ id: String) async {
        guard !uploading.contains(id), let ride = savedRide(id) else { return }
        guard let fit = store.fitData(ride) else {
            update(id) { $0.uploadError = "Die FIT-Datei fehlt auf dem Gerät." }
            return
        }
        uploading.insert(id)
        defer { uploading.remove(id) }
        do {
            let r = try await HAClient(baseURL: settings.haUrl, token: haToken).upload(fit: fit, name: ride.name)
            update(id) { $0.uploaded = true; $0.duplicate = r.duplicate; $0.uploadError = nil }
            showToast(r.duplicate ? "Diese Fahrt ist schon in Garmin Connect." : "In Garmin Connect hochgeladen.")
            log("Upload: \(ride.name) \(r.duplicate ? "war schon da" : "hochgeladen")")
        } catch {
            update(id) { $0.uploadError = error.localizedDescription }
            log("Upload fehlgeschlagen: \(error.localizedDescription)")
        }
    }

    private func update(_ id: String, _ change: (inout SavedRide) -> Void) {
        guard let i = rides.firstIndex(where: { $0.id == id }) else { return }
        change(&rides[i])
        try? store.save(rides[i])
    }

    /// Lädt beim Start nach, was beim letzten Mal nicht geklappt hat.
    private func retryPendingUploads() {
        guard settings.autoUpload, !haToken.isEmpty, !settings.haUrl.isEmpty else { return }
        let open = rides.filter { !$0.uploaded }.prefix(10).map(\.id)
        guard !open.isEmpty else { return }
        log("Upload: \(open.count) offene Fahrt(en), versuche erneut")
        Task { @MainActor in
            for id in open { await self.upload(id) }
        }
    }

    func testHomeAssistant() async -> (ok: Bool, message: String) {
        do {
            let message = try await HAClient(baseURL: settings.haUrl, token: haToken).test()
            return (true, message)
        } catch {
            return (false, error.localizedDescription)
        }
    }

    // MARK: Pulszone

    var hrBand: HRBand? { settings.hrBand }

    private func zoneTick(_ now: Date) {
        let st = HRZones.state(settings.hrBand, hr: heartRate)
        if st != zoneState { zoneState = st }
        guard let fire = alarm.tick(now: now.timeIntervalSince1970, state: st, riding: recording,
                                    delay: Double(settings.hrDelay), repeatEvery: Double(settings.hrRepeat)) else { return }
        fireAlert(fire == .high)
    }

    func fireAlert(_ high: Bool, test: Bool = false) {
        log("Pulszone: \(high ? "zu hoch" : "zu niedrig")\(test ? " (Test)" : "")")
        zoneFlash += 1
        if settings.hrAlertSound { audio.play(high ? .high : .low) }
        if settings.hrAlertHaptic { haptics.alert(high: high) }
        if settings.voiceOn && settings.voiceZone {
            let bpm = heartRate.map { ", \($0)" } ?? ""
            let text = (high ? "Puls zu hoch" : "Puls zu niedrig") + bpm
            DispatchQueue.main.asyncAfter(deadline: .now() + (settings.hrAlertSound ? 1.3 : 0)) { [weak self] in self?.audio.say(text) }
        }
    }

    // MARK: Sprach-Coach

    private func voiceTick() {
        guard settings.voiceOn, settings.voiceEvery > 0, let r = ride, !r.paused else { return }
        let minutes = r.samples.count / 60
        guard minutes > 0, minutes != lastVoiceMinute, minutes % settings.voiceEvery == 0 else { return }
        lastVoiceMinute = minutes
        let avg = Int((Double(r.samples.reduce(0) { $0 + $1.p }) / Double(max(1, r.samples.count))).rounded())
        var text = "\(Speech.duration(minutes * 60)). Schnitt \(avg) Watt. \(Speech.km(r.d))."
        if let hr = heartRate { text += " Puls \(hr)." }
        audio.say(text)
    }

    func toggleVoice() {
        settings.voiceOn.toggle()
        showToast(settings.voiceOn ? "Sprach-Coach an" : "Sprach-Coach aus")
        if settings.voiceOn { audio.say("Sprach-Coach an.") }
    }

    // MARK: Live-Aktivität

    func activityState(finishedSummary: RideSummary? = nil) -> TrainerActivityAttributes.ContentState {
        let el = finishedSummary?.timerSec ?? elapsed
        let running = recording && finishedSummary == nil
        return TrainerActivityAttributes.ContentState(
            power: finishedSummary.map { Int($0.avgPower.rounded()) } ?? (displayPower ?? 0),
            gear: gear,
            ergTarget: Int(ergTarget),
            isErg: mode == .erg,
            hr: finishedSummary?.avgHr.map { Int($0.rounded()) } ?? heartRate,
            cadence: cadence,
            zone: glowZone,
            elapsed: el,
            timerStart: running ? Date().addingTimeInterval(-Double(el)) : nil,
            distanceKm: (finishedSummary?.distance ?? distanceM) / 1000,
            status: finishedSummary != nil ? "Fertig · Ø" : statusWord
        )
    }

    private func updateActivity(force: Bool = false) {
        guard settings.liveActivity, ride != nil else { return }
        activity.update(activityState(), force: force)
    }

    // MARK: Bildschirm wach halten

    private func updateIdleTimer() {
        let want = settings.keepAwake && (ride != nil || trainerConnected)
        guard want != idleDisabled else { return }
        idleDisabled = want
        UIApplication.shared.isIdleTimerDisabled = want
    }

    func appDidEnterBackground() {
        store.saveCurrent(ride)
    }

    // MARK: Vorführmodus (nur Simulator-Bildschirmfotos)

    func prepareScreenshots() {
        var s = settings
        s.hrZoneOn = true
        s.hrZone = .z2
        s.hrMax = 190
        s.glow = .power
        s.ftp = 0
        s.voiceOn = false
        s.clickSound = false
        s.haUrl = s.haUrl.isEmpty ? "https://mein-pi.tailnet.ts.net" : s.haUrl
        settings = s
        pendingResume = nil
        store.saveCurrent(nil)

        let now = Int(Date().timeIntervalSince1970)
        if rides.isEmpty {
            let plan: [(daysAgo: Int, minutes: Int, ftp: Double, laps: [Int])] = [
                (2, 45, 285, []), (5, 60, 280, [600, 1800, 3000]), (9, 30, 275, []),
                (13, 70, 272, []), (20, 40, 268, []), (27, 50, 265, []),
            ]
            for (i, p) in plan.enumerated() {
                let start = now - p.daysAgo * 86_400 - 3600
                let r = DemoData.ride(start: start, seconds: p.minutes * 60, ftp: p.ftp, seed: UInt64(i + 1), laps: p.laps)
                guard let result = try? Recorder.finish(r, band: settings.hrBand, timeZone: .current) else { continue }
                var saved = result.0
                let fit = result.1
                saved.uploaded = i != 0
                if i == 0 { saved.uploadError = "Home Assistant ist nicht erreichbar (Beispieldaten)." }
                try? store.save(saved, fit: fit)
            }
            rides = store.loadAll()
        }

        startDemo()
        var r = DemoData.ride(start: now - 840, seconds: 840, ftp: 250, seed: 99)
        r.lapStarts = [now - 360]
        ride = r
        energyKj = r.samples.reduce(0) { $0 + Double($1.p) } / 1000
        ascentM = Summary.summarize(r.samples).ascent
        lastVoiceMinute = r.samples.count / 60
        gear = 11
        slope = r.samples.last?.sl ?? 2
        if settings.liveActivity { activity.start(state: activityState(), startedAt: rideStartDate) }
        log("Vorführmodus: Beispieldaten geladen")
    }

    // MARK: Hinweise

    func showToast(_ msg: String) {
        toast = msg
        toastWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.toast = nil }
        toastWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: w)
    }
}

/// Texte für die Sprachansagen.
enum Speech {
    static func duration(_ sec: Int) -> String {
        if sec < 60 { return sec == 1 ? "1 Sekunde" : "\(sec) Sekunden" }
        if sec < 3600 {
            let m = sec / 60, s = sec % 60
            let min = m == 1 ? "1 Minute" : "\(m) Minuten"
            return s == 0 ? min : "\(min) \(s)"
        }
        let h = sec / 3600, m = (sec / 60) % 60
        let hours = h == 1 ? "1 Stunde" : "\(h) Stunden"
        return m == 0 ? hours : "\(hours) \(m)"
    }

    static func km(_ meters: Double) -> String {
        let km = meters / 1000
        let s = String(format: "%.1f", km).replacingOccurrences(of: ".", with: ",")
        return "\(s) Kilometer"
    }
}
