import Foundation
import CoreBluetooth
import TrainerCore

/// Gemeinsame Grundlage: Dienste und Merkmale suchen, Werte weiterreichen.
class PeripheralLink: NSObject, CBPeripheralDelegate {
    let peripheral: CBPeripheral
    weak var manager: BLEManager?
    var manual = false
    var status: LinkStatus = .off {
        didSet { if oldValue != status { manager?.linksChanged() } }
    }

    var label: String { "Gerät" }
    var name: String { peripheral.name ?? "Gerät ohne Namen" }
    var serviceUUIDs: [CBUUID]? { nil }
    var model: AppModel? { manager?.model }

    init(peripheral: CBPeripheral, manager: BLEManager) {
        self.peripheral = peripheral
        self.manager = manager
        super.init()
        peripheral.delegate = self
    }

    func didConnect() {
        peripheral.delegate = self
        peripheral.discoverServices(serviceUUIDs)
    }

    func didDisconnect() {}
    func willClose() {}

    // Haken für die Unterklassen
    func characteristicsReady(_ service: CBService) {}
    func received(_ c: CBCharacteristic, _ value: Data) {}
    func wrote(_ c: CBCharacteristic, _ error: Error?) {}
    func notifyChanged(_ c: CBCharacteristic, _ error: Error?) {}

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            log("\(label): Dienste nicht lesbar (\(error.localizedDescription))")
            return
        }
        let services = p.services ?? []
        if services.isEmpty { log("\(label): keine passenden Dienste gefunden. Ist es das richtige Gerät?") }
        for s in services { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error {
            log("\(label): Merkmale nicht lesbar (\(error.localizedDescription))")
            return
        }
        characteristicsReady(service)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard error == nil, let v = c.value else { return }
        received(c, v)
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        wrote(c, error)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        if let error { log("\(label): Benachrichtigung für \(c.uuid.uuidString) nicht möglich (\(error.localizedDescription))") }
        notifyChanged(c, error)
    }
}

// MARK: - Rollentrainer (FTMS)

final class TrainerLink: PeripheralLink {
    override var label: String { "Trainer" }
    override var serviceUUIDs: [CBUUID]? { [CBUUID(string: FTMS.service)] }

    private(set) var supportsPower = true
    private(set) var supportsSim = true
    private(set) var range: (min: Int, max: Int) = (0, 2000)

    private let uBike = CBUUID(string: FTMS.indoorBikeData)
    private let uCP = CBUUID(string: FTMS.controlPoint)
    private let uFeature = CBUUID(string: FTMS.feature)
    private let uRange = CBUUID(string: FTMS.powerRange)

    private enum Cmd: Equatable { case power(Int), sim(Int) }

    private var cp: CBCharacteristic?
    private var queue: [[UInt8]] = []
    private var pending: Cmd?
    private var last: Cmd?
    private var lastAt = Date.distantPast
    private var busy = false
    private var busySince = Date.distantPast

    override func didDisconnect() {
        cp = nil; busy = false; queue = []; last = nil
    }

    override func characteristicsReady(_ service: CBService) {
        for c in service.characteristics ?? [] {
            if c.uuid == uFeature || c.uuid == uRange {
                peripheral.readValue(for: c)
            } else if c.uuid == uBike {
                peripheral.setNotifyValue(true, for: c)
            } else if c.uuid == uCP {
                cp = c
                peripheral.setNotifyValue(true, for: c)
            }
        }
        if cp == nil {
            log("Trainer: kein Control Point gefunden – nur Anzeige, keine Steuerung")
            status = .on
        }
    }

    override func notifyChanged(_ c: CBCharacteristic, _ error: Error?) {
        guard c.uuid == uCP else { return }
        // Steuerung anfordern und starten (auch wenn die Bestätigung fehlschlug, versuchen wir es)
        queue = [FTMS.requestControl, FTMS.start]
        last = nil
        status = .on
        log("Trainer: bereit (\(name))")
        model?.trainerReady()
        pump()
    }

    override func received(_ c: CBCharacteristic, _ v: Data) {
        if c.uuid == uBike {
            model?.onTrainerData(FTMS.parseBikeData(v))
        } else if c.uuid == uCP {
            if let r = FTMS.parseResponse(v), r.result != 1 {
                log(String(format: "Trainer: Befehl 0x%02x abgelehnt (Code %d)", r.opcode, r.result))
            }
        } else if c.uuid == uFeature {
            if let f = FTMS.parseFeature(v) {
                supportsPower = f.power
                supportsSim = f.sim
                log("Trainer: Leistungsvorgabe \(f.power ? "ja" : "nein"), Simulation \(f.sim ? "ja" : "nein") (\(hexString(v)))")
            } else {
                log("Trainer: Funktionsliste nicht lesbar, nehme Leistungsvorgabe an")
            }
        } else if c.uuid == uRange, let r = FTMS.parsePowerRange(v) {
            let maxSetting = Int(model?.settings.maxPower ?? 2000)
            range = (max(0, r.min), min(maxSetting, r.max))
            log("Trainer: Leistungsbereich \(range.min) bis \(range.max) W")
        }
    }

    override func wrote(_ c: CBCharacteristic, _ error: Error?) {
        guard c.uuid == uCP else { return }
        busy = false
        if let error { log("Trainer: Senden fehlgeschlagen (\(error.localizedDescription))") }
        if pending != nil || !queue.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in self?.pump() }
        }
    }

    func setTargetPower(_ w: Int) {
        pending = .power(min(range.max, max(range.min, w)))
        pump()
    }

    func setSimGrade(_ g: Double) {
        pending = .sim(Int((max(-15, min(20, g)) * 100).rounded()))
        pump()
    }

    func updateMaxPower(_ maxPower: Double) {
        range.max = min(range.max, Int(maxPower))
    }

    private func pump() {
        guard status == .on, let cp else { return }
        if busy && Date().timeIntervalSince(busySince) < 2 { return }
        busy = false
        var bytes: [UInt8]?
        if !queue.isEmpty {
            bytes = queue.removeFirst()
        } else if let p = pending {
            pending = nil
            let fresh = Date().timeIntervalSince(lastAt) < 4
            switch p {
            case .power(let w):
                if fresh, case .power(let lw)? = last, abs(lw - w) < 2 { return }
                bytes = FTMS.setTargetPower(w)
            case .sim(let g):
                if fresh && last == p { return }
                let s = model?.settings
                bytes = FTMS.setSimulation(gradePct: Double(g) / 100, crr: s?.crr ?? 0.004, cda: s?.cda ?? 0.32)
            }
            last = p
            lastAt = Date()
        }
        guard let bytes else { return }
        busy = true
        busySince = Date()
        peripheral.writeValue(Data(bytes), for: cp, type: .withResponse)
    }
}

// MARK: - Zwift Click

final class ClickLink: PeripheralLink {
    let number: Int
    override var label: String { "Click \(number)" }
    override var serviceUUIDs: [CBUUID]? { [CBUUID(string: ZwiftProtocol.service), CBUUID(string: ZwiftProtocol.rideService)] }

    private let uAsync = CBUUID(string: ZwiftProtocol.asyncChar)
    private let uSyncRx = CBUUID(string: ZwiftProtocol.syncRx)
    private let uSyncTx = CBUUID(string: ZwiftProtocol.syncTx)

    private var rx: CBCharacteristic?
    private var greeted = false
    private(set) var prev: ZwiftButtons = []
    private var repeatWork: DispatchWorkItem?
    private var repeatAction: ClickAction?
    private var repeatCount = 0

    init(peripheral: CBPeripheral, manager: BLEManager, number: Int) {
        self.number = number
        super.init(peripheral: peripheral, manager: manager)
    }

    override func didDisconnect() {
        greeted = false; rx = nil; prev = []
        repeatWork?.cancel()
    }

    override func willClose() {
        repeatWork?.cancel()
    }

    override func characteristicsReady(_ service: CBService) {
        for c in service.characteristics ?? [] {
            if c.uuid == uAsync || c.uuid == uSyncTx {
                if c.properties.contains(.notify) || c.properties.contains(.indicate) {
                    peripheral.setNotifyValue(true, for: c)
                }
            } else if c.uuid == uSyncRx {
                rx = c
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.greet() }
    }

    private func greet() {
        guard !greeted else { return }
        guard let rx else {
            log("\(label): Schreibkanal fehlt, Begrüßung nicht möglich")
            status = .on
            return
        }
        greeted = true
        let type: CBCharacteristicWriteType = rx.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(Data(ZwiftProtocol.handshake), for: rx, type: type)
        status = .on
        log("\(label): Begrüßung gesendet")
        model?.showToast("Click verbunden. Drück Plus zum Testen.")
    }

    override func received(_ c: CBCharacteristic, _ v: Data) {
        guard let mask = ZwiftProtocol.parseButtons(v) else {
            if !ZwiftProtocol.isKeepAlive(v) { log("\(label): \(hexString(v))") }
            return
        }
        log("\(label): Tasten \(String(format: "%04x", mask.rawValue)) \(mask.isEmpty ? "" : mask.label) (\(hexString(v)))")
        let fresh = mask.subtracting(prev)
        prev = mask
        repeatWork?.cancel()
        repeatWork = nil
        guard let model, let action = model.handleClickPress(fresh) else { return }
        model.perform(action)
        guard action.repeats else { return }
        repeatAction = action
        repeatCount = 0
        scheduleRepeat(after: ShiftGuard.holdDelay)
    }

    /// Gedrückt halten: wiederholt die Aktion, solange dieselbe Taste unten ist.
    private func scheduleRepeat(after delay: Double) {
        let work = DispatchWorkItem { [weak self] in
            guard let self, let model = self.model, let action = self.repeatAction,
                  self.repeatCount < ShiftGuard.holdMax, model.clickAction(for: self.prev) == action else { return }
            self.repeatCount += 1
            model.perform(action)
            self.scheduleRepeat(after: ShiftGuard.holdInterval)
        }
        repeatWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}

// MARK: - Herzfrequenz

final class HeartRateLink: PeripheralLink {
    override var label: String { "Puls" }
    override var serviceUUIDs: [CBUUID]? { [CBUUID(string: HeartRateProtocol.service)] }
    private let uMeasure = CBUUID(string: HeartRateProtocol.measurement)

    override func characteristicsReady(_ service: CBService) {
        for c in service.characteristics ?? [] where c.uuid == uMeasure {
            peripheral.setNotifyValue(true, for: c)
        }
    }

    override func notifyChanged(_ c: CBCharacteristic, _ error: Error?) {
        guard c.uuid == uMeasure, error == nil else { return }
        status = .on
        log("Puls: bereit (\(name))")
    }

    override func received(_ c: CBCharacteristic, _ v: Data) {
        guard c.uuid == uMeasure, let bpm = HeartRateProtocol.parse(v) else { return }
        model?.onHeartRate(bpm)
    }
}
