import Foundation
import CoreBluetooth
import Combine
import TrainerCore

enum DeviceRole: String, CaseIterable, Identifiable {
    case trainer, click, hr
    var id: String { rawValue }

    var title: String {
        switch self {
        case .trainer: return "Rollentrainer"
        case .click: return "Zwift Click"
        case .hr: return "Puls"
        }
    }

    var symbol: String {
        switch self {
        case .trainer: return "bicycle"
        case .click: return "plusminus.circle"
        case .hr: return "heart.fill"
        }
    }

    var hint: String {
        switch self {
        case .trainer: return "Kurz antreten, damit der Trainer wach ist. Andere Apps wie Zwift vorher schließen."
        case .click: return "Eine Taste am Click drücken, damit er sichtbar wird. Erscheinen zwei Einträge, beide koppeln."
        case .hr: return "Garmin-Uhr: „Herzfrequenz übertragen“ einschalten. Brustgurt: anfeuchten und anlegen."
        }
    }
}

enum LinkStatus: Equatable {
    case off, connecting, on

    var word: String {
        switch self {
        case .off: return "Nicht verbunden"
        case .connecting: return "Verbinde …"
        case .on: return "Verbunden"
        }
    }
}

struct DiscoveredDevice: Identifiable {
    let id: UUID
    var name: String
    var rssi: Int
    var matches: Bool
    let peripheral: CBPeripheral
}

/// Sucht Geräte, verbindet sie und hält die Verbindung (auch im Hintergrund).
final class BLEManager: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published private(set) var btState: CBManagerState = .unknown
    @Published private(set) var discovered: [DiscoveredDevice] = []
    @Published private(set) var scanRole: DeviceRole?
    @Published var showAll = false {
        didSet { if let r = scanRole { startScan(r) } }
    }
    @Published private(set) var revision = 0

    private(set) var trainer: TrainerLink?
    private(set) var hr: HeartRateLink?
    private(set) var clicks: [ClickLink] = []
    weak var model: AppModel?

    private var central: CBCentralManager!
    private var lastListUpdate = Date.distantPast

    private enum Key {
        static let trainer = "ble.trainer", hr = "ble.hr", clicks = "ble.clicks"
    }

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: true])
    }

    var allLinks: [PeripheralLink] {
        var out: [PeripheralLink] = []
        if let trainer { out.append(trainer) }
        if let hr { out.append(hr) }
        out.append(contentsOf: clicks)
        return out
    }

    func linksChanged() {
        revision += 1
        model?.devicesChanged()
    }

    // MARK: Zustand

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        btState = c.state
        switch c.state {
        case .poweredOn:
            log("Bluetooth bereit")
            reconnectKnown()
            if let r = scanRole { startScan(r) }
        case .poweredOff: log("Bluetooth ist ausgeschaltet")
        case .unauthorized: log("Bluetooth-Zugriff verweigert: Einstellungen → Trainer → Bluetooth erlauben")
        case .unsupported: log("Dieses Gerät kann kein Bluetooth LE")
        default: break
        }
    }

    var stateProblem: String? {
        switch btState {
        case .poweredOff: return "Bluetooth ist aus. Schalte es im Kontrollzentrum ein."
        case .unauthorized: return "Die App darf Bluetooth nicht nutzen. Erlaube es unter Einstellungen → Trainer → Bluetooth."
        case .unsupported: return "Dieses Gerät unterstützt kein Bluetooth LE."
        default: return nil
        }
    }

    // MARK: Bekannte Geräte automatisch verbinden

    private func reconnectKnown() {
        let d = UserDefaults.standard
        if trainer == nil, let s = d.string(forKey: Key.trainer), let id = UUID(uuidString: s),
           let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            let l = TrainerLink(peripheral: p, manager: self)
            trainer = l
            open(l)
        }
        if hr == nil, let s = d.string(forKey: Key.hr), let id = UUID(uuidString: s),
           let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            let l = HeartRateLink(peripheral: p, manager: self)
            hr = l
            open(l)
        }
        let ids = (d.stringArray(forKey: Key.clicks) ?? []).compactMap(UUID.init(uuidString:))
        for p in central.retrievePeripherals(withIdentifiers: ids) where !clicks.contains(where: { $0.peripheral.identifier == p.identifier }) {
            let l = ClickLink(peripheral: p, manager: self, number: clicks.count + 1)
            clicks.append(l)
            open(l)
        }
    }

    private func remember(_ role: DeviceRole, _ id: UUID?) {
        let d = UserDefaults.standard
        switch role {
        case .trainer: d.set(id?.uuidString, forKey: Key.trainer)
        case .hr: d.set(id?.uuidString, forKey: Key.hr)
        case .click:
            var list = d.stringArray(forKey: Key.clicks) ?? []
            if let id { if !list.contains(id.uuidString) { list.append(id.uuidString) } } else { list = [] }
            d.set(list, forKey: Key.clicks)
        }
    }

    // MARK: Suche

    func startScan(_ role: DeviceRole) {
        scanRole = role
        discovered = []
        guard central.state == .poweredOn else { return }
        central.stopScan()
        var services: [CBUUID]?
        if !showAll {
            switch role {
            case .trainer: services = [CBUUID(string: FTMS.service)]
            case .hr: services = [CBUUID(string: HeartRateProtocol.service)]
            case .click: services = nil // der Click wird an Name und Herstellerkennung erkannt
            }
        }
        central.scanForPeripherals(withServices: services, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        log("Suche: \(role.title)\(showAll ? " (alle Geräte)" : "")")
    }

    func stopScan() {
        if central.state == .poweredOn { central.stopScan() }
        scanRole = nil
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        guard let role = scanRole else { return }
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name
        let uuids = (ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let mfr = ad[CBAdvertisementDataManufacturerDataKey] as? Data
        let matches: Bool
        switch role {
        case .trainer: matches = !showAll || uuids.contains(CBUUID(string: FTMS.service))
        case .hr: matches = !showAll || uuids.contains(CBUUID(string: HeartRateProtocol.service))
        case .click:
            matches = ZwiftProtocol.looksLikeZwift(name: name, manufacturerData: mfr)
                || uuids.contains(CBUUID(string: ZwiftProtocol.rideService))
                || uuids.contains(CBUUID(string: ZwiftProtocol.service))
        }
        if !matches && !showAll { return }
        if name == nil && !matches { return }
        let r = rssi.intValue == 127 ? -100 : rssi.intValue
        if let i = discovered.firstIndex(where: { $0.id == p.identifier }) {
            guard abs(discovered[i].rssi - r) >= 4 || Date().timeIntervalSince(lastListUpdate) > 1.5 else { return }
            discovered[i].rssi = r
            if let name { discovered[i].name = name }
        } else {
            discovered.append(DiscoveredDevice(id: p.identifier, name: name ?? "Gerät ohne Namen", rssi: r, matches: matches, peripheral: p))
        }
        lastListUpdate = Date()
        discovered.sort { ($0.matches ? 1 : 0, $0.rssi) > ($1.matches ? 1 : 0, $1.rssi) }
    }

    // MARK: Verbinden und Trennen

    func connect(_ device: DiscoveredDevice, as role: DeviceRole) {
        stopScan()
        let p = device.peripheral
        switch role {
        case .trainer:
            if let t = trainer { close(t) }
            model?.stopDemo()
            let l = TrainerLink(peripheral: p, manager: self)
            trainer = l
            open(l)
        case .hr:
            if let h = hr { close(h) }
            let l = HeartRateLink(peripheral: p, manager: self)
            hr = l
            open(l)
        case .click:
            if clicks.contains(where: { $0.peripheral.identifier == p.identifier && $0.status != .off }) {
                model?.showToast("Dieser Click ist schon verbunden.")
                return
            }
            clicks.removeAll { $0.peripheral.identifier == p.identifier }
            let l = ClickLink(peripheral: p, manager: self, number: clicks.count + 1)
            clicks.append(l)
            open(l)
        }
        remember(role, p.identifier)
    }

    private func open(_ link: PeripheralLink) {
        link.manual = false
        link.status = .connecting
        central.connect(link.peripheral, options: nil)
        linksChanged()
    }

    private func close(_ link: PeripheralLink) {
        link.manual = true
        link.willClose()
        if link.peripheral.state != .disconnected { central.cancelPeripheralConnection(link.peripheral) }
        link.status = .off
    }

    /// Trennt alle Geräte einer Art und vergisst sie (kein automatisches Verbinden mehr).
    func disconnect(_ role: DeviceRole) {
        switch role {
        case .trainer: if let t = trainer { close(t) }; trainer = nil
        case .hr: if let h = hr { close(h) }; hr = nil
        case .click: clicks.forEach { close($0) }; clicks = []
        }
        remember(role, nil)
        linksChanged()
    }

    private func link(for p: CBPeripheral) -> PeripheralLink? {
        allLinks.first { $0.peripheral.identifier == p.identifier }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        guard let l = link(for: p) else { return }
        log("\(l.label): verbunden mit \(l.name), suche Dienste")
        l.didConnect()
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard let l = link(for: p) else { return }
        log("\(l.label): Verbindung fehlgeschlagen (\(error?.localizedDescription ?? "unbekannt"))")
        guard !l.manual else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak l] in
            guard let self, let l, !l.manual, self.central.state == .poweredOn else { return }
            self.central.connect(l.peripheral, options: nil)
        }
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard let l = link(for: p) else { return }
        l.didDisconnect()
        if l.manual {
            l.status = .off
            return
        }
        // Ohne Zeitlimit: iOS verbindet von selbst, sobald das Gerät wieder da ist.
        log("\(l.label): Verbindung verloren, verbinde neu")
        l.status = .connecting
        central.connect(p, options: nil)
        model?.showToast("\(l.label): Verbindung verloren, verbinde neu …")
    }
}
