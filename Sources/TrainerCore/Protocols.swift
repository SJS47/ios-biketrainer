import Foundation

// MARK: - Bluetooth FTMS (Fitness Machine Service)

public enum FTMS {
    public static let service = "1826"
    public static let indoorBikeData = "2AD2"
    public static let controlPoint = "2AD9"
    public static let feature = "2ACC"
    public static let powerRange = "2AD8"

    public struct BikeData: Equatable, Sendable {
        public var speedKmh: Double?
        public var cadence: Double?
        public var power: Int?
        public var hr: Int?

        public init(speedKmh: Double? = nil, cadence: Double? = nil, power: Int? = nil, hr: Int? = nil) {
            self.speedKmh = speedKmh; self.cadence = cadence; self.power = power; self.hr = hr
        }
    }

    /// Indoor Bike Data (0x2AD2) auslesen. Bei gekürzten Paketen gilt, was gelesen wurde.
    public static func parseBikeData(_ data: Data) -> BikeData {
        let b = [UInt8](data)
        var out = BikeData()
        guard b.count >= 2 else { return out }
        let f = UInt16(b[0]) | UInt16(b[1]) << 8
        var i = 2
        func u16() -> Int? { guard i + 1 < b.count else { return nil }; defer { i += 2 }; return Int(b[i]) | Int(b[i + 1]) << 8 }
        func s16() -> Int? { u16().map { $0 >= 0x8000 ? $0 - 0x10000 : $0 } }
        func skip(_ n: Int) -> Bool { guard i + n <= b.count else { return false }; i += n; return true }

        if f & 0x0001 == 0 { guard let v = u16() else { return out }; out.speedKmh = Double(v) / 100 }
        if f & 0x0002 != 0 { guard skip(2) else { return out } }
        if f & 0x0004 != 0 { guard let v = u16() else { return out }; out.cadence = Double(v) / 2 }
        if f & 0x0008 != 0 { guard skip(2) else { return out } }
        if f & 0x0010 != 0 { guard skip(3) else { return out } }
        if f & 0x0020 != 0 { guard skip(2) else { return out } }
        if f & 0x0040 != 0 { guard let v = s16() else { return out }; out.power = v }
        if f & 0x0080 != 0 { guard skip(2) else { return out } }
        if f & 0x0100 != 0 { guard skip(5) else { return out } }
        if f & 0x0200 != 0 { guard i < b.count else { return out }; out.hr = Int(b[i]); i += 1 }
        return out
    }

    /// Fitness Machine Feature (0x2ACC): unterstützt der Trainer Zielleistung und Simulation?
    public static func parseFeature(_ data: Data) -> (power: Bool, sim: Bool)? {
        let b = [UInt8](data)
        guard b.count >= 8 else { return nil }
        let target = UInt32(b[4]) | UInt32(b[5]) << 8 | UInt32(b[6]) << 16 | UInt32(b[7]) << 24
        return (target & (1 << 3) != 0, target & (1 << 13) != 0)
    }

    /// Supported Power Range (0x2AD8): min und max in Watt.
    public static func parsePowerRange(_ data: Data) -> (min: Int, max: Int)? {
        let b = [UInt8](data)
        guard b.count >= 4 else { return nil }
        func s16(_ i: Int) -> Int { let v = Int(b[i]) | Int(b[i + 1]) << 8; return v >= 0x8000 ? v - 0x10000 : v }
        return (s16(0), s16(2))
    }

    public static let requestControl: [UInt8] = [0x00]
    public static let start: [UInt8] = [0x07]

    public static func setTargetPower(_ watts: Int) -> [UInt8] {
        let w = max(0, min(0x7fff, watts))
        return [0x05, UInt8(w & 0xff), UInt8((w >> 8) & 0xff)]
    }

    /// Simulationsparameter: Steigung in Prozent, Rollwiderstand, CdA.
    public static func setSimulation(gradePct: Double, crr: Double, cda: Double) -> [UInt8] {
        let g = Int((max(-15, min(20, gradePct)) * 100).rounded()) & 0xffff
        let crrB = UInt8(max(0, min(255, (crr * 10000).rounded())))
        let cw = UInt8(max(0, min(255, (0.5 * 1.2 * cda * 100).rounded())))
        return [0x11, 0, 0, UInt8(g & 0xff), UInt8(g >> 8), crrB, cw]
    }

    /// Antwort am Control Point: (Befehl, Ergebnis). Ergebnis 1 = erfolgreich.
    public static func parseResponse(_ data: Data) -> (opcode: UInt8, result: UInt8)? {
        let b = [UInt8](data)
        guard b.count >= 3, b[0] == 0x80 else { return nil }
        return (b[1], b[2])
    }
}

// MARK: - Herzfrequenz (Heart Rate Service)

public enum HeartRateProtocol {
    public static let service = "180D"
    public static let measurement = "2A37"

    public static func parse(_ data: Data) -> Int? {
        let b = [UInt8](data)
        guard b.count >= 2 else { return nil }
        if b[0] & 1 != 0 {
            guard b.count >= 3 else { return nil }
            return Int(b[1]) | Int(b[2]) << 8
        }
        return Int(b[1])
    }
}

// MARK: - Zwift Click (v1 und v2)

public struct ZwiftButtons: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let left = ZwiftButtons(rawValue: 0x1)
    public static let up = ZwiftButtons(rawValue: 0x2)
    public static let right = ZwiftButtons(rawValue: 0x4)
    public static let down = ZwiftButtons(rawValue: 0x8)
    public static let a = ZwiftButtons(rawValue: 0x10)
    public static let b = ZwiftButtons(rawValue: 0x20)
    public static let y = ZwiftButtons(rawValue: 0x40)
    public static let z = ZwiftButtons(rawValue: 0x80)
    public static let minus = ZwiftButtons(rawValue: 0x100)
    public static let shiftDownLeft = ZwiftButtons(rawValue: 0x200)
    public static let plus = ZwiftButtons(rawValue: 0x1000)
    public static let shiftDownRight = ZwiftButtons(rawValue: 0x2000)

    /// Lesbarer Name für das Protokoll und die Einstellungen.
    public var label: String {
        let names: [(ZwiftButtons, String)] = [(.plus, "Plus"), (.minus, "Minus"), (.a, "A"), (.b, "B"), (.y, "Y"), (.z, "Z"),
                                               (.up, "Hoch"), (.down, "Runter"), (.left, "Links"), (.right, "Rechts"),
                                               (.shiftDownLeft, "Schalter links"), (.shiftDownRight, "Schalter rechts")]
        let found = names.filter { contains($0.0) }.map { $0.1 }
        return found.isEmpty ? String(format: "0x%04x", rawValue) : found.joined(separator: " + ")
    }
}

public enum ZwiftProtocol {
    public static let service = "00000001-19CA-4651-86E5-FA29DCDD09D1"
    public static let rideService = "FC82"
    public static let asyncChar = "00000002-19CA-4651-86E5-FA29DCDD09D1"
    public static let syncRx = "00000003-19CA-4651-86E5-FA29DCDD09D1"
    public static let syncTx = "00000004-19CA-4651-86E5-FA29DCDD09D1"
    /// Bluetooth-Herstellerkennung von Zwift
    public static let companyId: UInt16 = 0x094a

    public static let rideOn: [UInt8] = [0x52, 0x69, 0x64, 0x65, 0x4f, 0x6e]
    public static var handshake: [UInt8] { rideOn + [0x02, 0x03] }

    /// Nachrichten, die regelmäßig kommen und nicht ins Protokoll müssen.
    public static func isKeepAlive(_ data: Data) -> Bool {
        guard let op = data.first else { return true }
        return op == 0x15 || op == 0x19
    }

    static func readVarint(_ b: [UInt8], _ pos: inout Int) -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard pos < b.count else { return nil }
            let byte = b[pos]; pos += 1
            if shift < 64 { result |= UInt64(byte & 0x7f) << shift }
            shift += 7
            if byte & 0x80 == 0 || shift >= 64 { return result }
        }
    }

    /// Liest die Varint-Felder einer Protobuf-Nachricht (Feldnummer → Wert).
    public static func readProtoVarints(_ b: [UInt8]) -> [Int: UInt64] {
        var out: [Int: UInt64] = [:]
        var pos = 0
        while pos < b.count {
            guard let key = readVarint(b, &pos) else { break }
            let field = Int(key >> 3), wire = key & 7
            switch wire {
            case 0:
                guard let v = readVarint(b, &pos) else { return out }
                out[field] = v
            case 2:
                guard let len = readVarint(b, &pos) else { return out }
                pos += Int(min(len, UInt64(b.count)))
            case 5: pos += 4
            case 1: pos += 8
            default: return out
            }
        }
        return out
    }

    /// Gedrückte Tasten, oder nil, wenn die Nachricht keine Tastennachricht ist.
    public static func parseButtons(_ data: Data) -> ZwiftButtons? {
        let b = [UInt8](data)
        guard let op = b.first else { return nil }
        let body = Array(b.dropFirst())
        if op == 0x23 { // Zwift Ride / Click v2: Bit = 0 bedeutet gedrückt
            guard let v = readProtoVarints(body)[1] else { return nil }
            return ZwiftButtons(rawValue: UInt32(~UInt32(truncatingIfNeeded: v) & 0xffff))
        }
        if op == 0x37 { // Zwift Click v1: Feld 1 = Plus, Feld 2 = Minus, 0 = gedrückt
            let f = readProtoVarints(body)
            var m: ZwiftButtons = []
            if f[1] == 0 { m.insert(.plus) }
            if f[2] == 0 { m.insert(.minus) }
            return m
        }
        return nil
    }

    /// Erkennt einen Zwift-Controller an den Werbedaten.
    public static func looksLikeZwift(name: String?, manufacturerData: Data?) -> Bool {
        if let n = name, n.lowercased().hasPrefix("zwift") { return true }
        if let m = manufacturerData, m.count >= 2 {
            return UInt16(m[m.startIndex]) | UInt16(m[m.startIndex + 1]) << 8 == companyId
        }
        return false
    }
}

public func hexString(_ data: Data) -> String {
    data.map { String(format: "%02x", $0) }.joined(separator: " ")
}
