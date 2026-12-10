import Foundation
import TrainerCore

enum DownButtons: String, Codable, CaseIterable {
    case both, b, minus

    var label: String {
        switch self {
        case .both: return "Minus und B"
        case .b: return "Nur B"
        case .minus: return "Nur Minus"
        }
    }
}

enum GlowSource: String, Codable, CaseIterable {
    case power, hr, off

    var label: String {
        switch self {
        case .power: return "Leistungszone"
        case .hr: return "Pulszone"
        case .off: return "Aus"
        }
    }
}

/// Alle Einstellungen. Der Home-Assistant-Token liegt nicht hier, sondern im Schlüsselbund.
struct AppSettings: Codable, Equatable {
    // Fahrer und Rad
    var mass = 85.0
    var maxPower = 600.0
    var chainring = 40.0
    var cog = 14.0
    var cda = 0.32
    var crr = 0.004
    /// 0 = aus den Fahrten schätzen
    var ftp = 0.0

    // Schalten
    var downButtons = DownButtons.both
    var lapMask: UInt32 = 0
    var haptics = true
    var clickSound = false

    // Cockpit
    var glow = GlowSource.power
    var keepAwake = true
    var liveActivity = true
    var chartWindow = 900

    // Automatik
    var autoStart = false
    var autoPause = true

    // Sprach-Coach
    var voiceOn = true
    var voiceEvery = 5
    var voiceZone = true
    var voiceLaps = true
    var voiceRecords = true
    var voicePause = true

    // Home Assistant
    var haUrl = ""
    var autoUpload = true

    // Pulszone
    var hrZoneOn = false
    var hrMax = 190
    var hrZone = HRZoneChoice.z2
    var hrLo = 120
    var hrHi = 140
    var hrDelay = 10
    var hrRepeat = 30
    var hrAlertSound = true
    var hrAlertHaptic = true

    init() {}

    var setup: RiderSetup {
        RiderSetup(mass: mass, crr: crr, cda: cda, chainring: chainring, cog: cog, maxPower: maxPower)
    }

    var hrBand: HRBand? {
        HRZones.band(enabled: hrZoneOn, choice: hrZone, hrMax: hrMax, lo: hrLo, hi: hrHi)
    }

    var downMask: ZwiftButtons {
        switch downButtons {
        case .both: return [.b, .minus]
        case .b: return .b
        case .minus: return .minus
        }
    }

    // Fehlende Schlüssel (z. B. nach einem Update) bekommen den Standardwert.
    enum CodingKeys: String, CodingKey {
        case mass, maxPower, chainring, cog, cda, crr, ftp, downButtons, lapMask, haptics, clickSound, glow, keepAwake,
             liveActivity, chartWindow, autoStart, autoPause, voiceOn, voiceEvery, voiceZone, voiceLaps, voiceRecords,
             voicePause, haUrl, autoUpload, hrZoneOn, hrMax, hrZone, hrLo, hrHi, hrDelay, hrRepeat, hrAlertSound, hrAlertHaptic
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        mass = v(.mass, d.mass); maxPower = v(.maxPower, d.maxPower); chainring = v(.chainring, d.chainring)
        cog = v(.cog, d.cog); cda = v(.cda, d.cda); crr = v(.crr, d.crr); ftp = v(.ftp, d.ftp)
        downButtons = v(.downButtons, d.downButtons); lapMask = v(.lapMask, d.lapMask)
        haptics = v(.haptics, d.haptics); clickSound = v(.clickSound, d.clickSound)
        glow = v(.glow, d.glow); keepAwake = v(.keepAwake, d.keepAwake); liveActivity = v(.liveActivity, d.liveActivity)
        chartWindow = v(.chartWindow, d.chartWindow)
        autoStart = v(.autoStart, d.autoStart); autoPause = v(.autoPause, d.autoPause)
        voiceOn = v(.voiceOn, d.voiceOn); voiceEvery = v(.voiceEvery, d.voiceEvery); voiceZone = v(.voiceZone, d.voiceZone)
        voiceLaps = v(.voiceLaps, d.voiceLaps); voiceRecords = v(.voiceRecords, d.voiceRecords); voicePause = v(.voicePause, d.voicePause)
        haUrl = v(.haUrl, d.haUrl); autoUpload = v(.autoUpload, d.autoUpload)
        hrZoneOn = v(.hrZoneOn, d.hrZoneOn); hrMax = v(.hrMax, d.hrMax); hrZone = v(.hrZone, d.hrZone)
        hrLo = v(.hrLo, d.hrLo); hrHi = v(.hrHi, d.hrHi); hrDelay = v(.hrDelay, d.hrDelay); hrRepeat = v(.hrRepeat, d.hrRepeat)
        hrAlertSound = v(.hrAlertSound, d.hrAlertSound); hrAlertHaptic = v(.hrAlertHaptic, d.hrAlertHaptic)
    }

    static let key = "trainer.settings"

    static func load() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
