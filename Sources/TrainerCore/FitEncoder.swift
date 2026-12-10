import Foundation

/// Schreibt eine FIT-Aktivitätsdatei (Radfahren, Indoor Cycling), wie sie Garmin Connect annimmt.
/// 1:1 aus der Web-App übernommen, erweitert um mehrere Runden.
public enum FitEncoder {
    public enum FitError: Error, LocalizedError {
        case empty
        public var errorDescription: String? { "Die Fahrt enthält keine Daten." }
    }

    static let epoch = 631_065_600 // 1989-12-31T00:00:00Z in Unix-Sekunden

    enum FT: UInt8 {
        case enumT = 0x00, u8 = 0x02, u16 = 0x84, u32 = 0x86, u32z = 0x8c

        var size: Int {
            switch self {
            case .enumT, .u8: return 1
            case .u16: return 2
            case .u32, .u32z: return 4
            }
        }

        var invalid: UInt32 {
            switch self {
            case .enumT, .u8: return 0xff
            case .u16: return 0xffff
            case .u32: return 0xffff_ffff
            case .u32z: return 0
            }
        }
    }

    struct MsgDef {
        let local: UInt8
        let global: UInt16
        let fields: [(UInt8, FT)]
    }

    static let fileId = MsgDef(local: 0, global: 0, fields: [(0, .enumT), (1, .u16), (2, .u16), (3, .u32z), (4, .u32)])
    static let event = MsgDef(local: 1, global: 21, fields: [(253, .u32), (0, .enumT), (1, .enumT)])
    static let record = MsgDef(local: 2, global: 20, fields: [(253, .u32), (7, .u16), (4, .u8), (3, .u8), (6, .u16), (5, .u32), (2, .u16)])
    static let lap = MsgDef(local: 3, global: 19, fields: [
        (253, .u32), (254, .u16), (0, .enumT), (1, .enumT), (2, .u32), (7, .u32), (8, .u32),
        (9, .u32), (11, .u16), (13, .u16), (14, .u16), (15, .u8), (16, .u8), (17, .u8), (18, .u8),
        (19, .u16), (20, .u16), (21, .u16), (24, .enumT), (25, .enumT),
    ])
    static let session = MsgDef(local: 4, global: 18, fields: [
        (253, .u32), (254, .u16), (0, .enumT), (1, .enumT), (2, .u32), (5, .enumT), (6, .enumT),
        (7, .u32), (8, .u32), (9, .u32), (11, .u16), (14, .u16), (15, .u16), (16, .u8), (17, .u8),
        (18, .u8), (19, .u8), (20, .u16), (21, .u16), (22, .u16), (25, .u16), (26, .u16), (28, .enumT),
        (34, .u16),
    ])
    static let activity = MsgDef(local: 5, global: 34, fields: [(253, .u32), (0, .u32), (1, .u16), (2, .enumT), (3, .enumT), (4, .enumT), (5, .u32)])

    static let crcTable: [UInt16] = [0x0000, 0xcc01, 0xd801, 0x1400, 0xf001, 0x3c00, 0x2800, 0xe401,
                                     0xa001, 0x6c00, 0x7800, 0xb401, 0x5000, 0x9c01, 0x8801, 0x4400]

    public static func crc(_ bytes: [UInt8], _ range: Range<Int>) -> UInt16 {
        var crc: UInt16 = 0
        for i in range {
            let b = UInt16(bytes[i])
            var tmp = crcTable[Int(crc & 0xf)]
            crc = (crc >> 4) & 0x0fff
            crc = crc ^ tmp ^ crcTable[Int(b & 0xf)]
            tmp = crcTable[Int(crc & 0xf)]
            crc = (crc >> 4) & 0x0fff
            crc = crc ^ tmp ^ crcTable[Int((b >> 4) & 0xf)]
        }
        return crc
    }

    struct Writer {
        var buf: [UInt8] = []
        var defined = Set<UInt8>()

        mutating func u8(_ v: UInt32) { buf.append(UInt8(v & 0xff)) }
        mutating func u16(_ v: UInt32) { u8(v); u8(v >> 8) }
        mutating func u32(_ v: UInt32) { u16(v & 0xffff); u16((v >> 16) & 0xffff) }

        mutating func write(_ def: MsgDef, _ values: [UInt8: Double?]) {
            if !defined.contains(def.local) {
                u8(0x40 | UInt32(def.local)); u8(0); u8(0); u16(UInt32(def.global)); u8(UInt32(def.fields.count))
                for (num, type) in def.fields { u8(UInt32(num)); u8(UInt32(type.size)); u8(UInt32(type.rawValue)) }
                defined.insert(def.local)
            }
            u8(UInt32(def.local))
            for (num, type) in def.fields {
                var out = type.invalid
                if let maybe = values[num], let v = maybe, v.isFinite {
                    let maxV = type.invalid == 0 ? Double(UInt32.max) : Double(type.invalid - 1)
                    // Math.round aus JavaScript: x.5 rundet nach oben
                    out = UInt32(Swift.max(0, Swift.min(maxV, (v + 0.5).rounded(.down))))
                }
                switch type.size {
                case 1: u8(out)
                case 2: u16(out)
                default: u32(out)
                }
            }
        }

        func finish() -> Data {
            var header: [UInt8] = [14, 0x20, 0x54, 0x08, 0, 0, 0, 0, 0x2e, 0x46, 0x49, 0x54, 0, 0] // ".FIT", Profil 2132
            let size = buf.count
            header[4] = UInt8(size & 0xff); header[5] = UInt8((size >> 8) & 0xff)
            header[6] = UInt8((size >> 16) & 0xff); header[7] = UInt8((size >> 24) & 0xff)
            let hcrc = FitEncoder.crc(header, 0..<12)
            header[12] = UInt8(hcrc & 0xff); header[13] = UInt8(hcrc >> 8)
            var out = header + buf
            let c = FitEncoder.crc(out, 0..<out.count)
            out.append(UInt8(c & 0xff)); out.append(UInt8(c >> 8))
            return Data(out)
        }
    }

    static func fitTime(_ t: Int) -> Double { Double(t - epoch) }

    /// Baut die FIT-Datei. `lapStarts` sind die Startzeiten weiterer Runden.
    public static func build(samples rec: [Sample], events: [RideEvent], lapStarts: [Int] = [], tzOffsetMin: Int) throws -> Data {
        guard let first = rec.first, let lastSample = rec.last else { throw FitError.empty }
        let start = first.t, end = lastSample.t
        let sum = Summary.summarize(rec)
        var w = Writer()
        w.write(fileId, [0: 4, 1: 255, 2: 1, 3: Double((start % 0xfff_ffff) + 1), 4: fitTime(start)])

        let evs = events.isEmpty ? [RideEvent(t: start, kind: .start)] : events
        var ei = 0
        func flush(upTo: Int) {
            while ei < evs.count && evs[ei].t <= upTo {
                let e = evs[ei]; ei += 1
                w.write(event, [253: fitTime(e.t), 0: 0, 1: e.kind == .start ? 0 : 4])
            }
        }
        for s in rec {
            flush(upTo: s.t)
            w.write(record, [
                253: fitTime(s.t), 7: Double(s.p), 4: s.c.map(Double.init), 3: s.hr.flatMap { $0 > 0 ? Double($0) : nil },
                6: s.v * 1000, 5: s.d * 100, 2: (s.alt + 500) * 5,
            ])
        }
        flush(upTo: Int.max)
        if evs.last?.kind != .stop { w.write(event, [253: fitTime(end), 0: 0, 1: 4]) }

        func common(_ s: RideSummary, startT: Int, endT: Int) -> [UInt8: Double?] {
            [
                253: fitTime(endT), 2: fitTime(startT), 7: Double(s.elapsedSec * 1000), 8: Double(s.timerSec * 1000),
                9: s.distance * 100, 11: s.kcal, 13: s.avgSpeed * 1000, 14: s.maxSpeed * 1000,
                15: s.avgHr, 16: s.maxHr, 17: s.avgCad, 18: s.maxCad, 19: s.avgPower, 20: s.maxPower, 21: s.ascent,
            ]
        }

        let ranges = Summary.lapRanges(samples: rec, lapStarts: lapStarts)
        for (i, r) in ranges.enumerated() {
            let part = Array(rec[r])
            let ls = Summary.summarize(part, previous: r.lowerBound > 0 ? rec[r.lowerBound - 1] : nil)
            var v = common(ls, startT: part[0].t, endT: part[part.count - 1].t)
            v[254] = Double(i); v[0] = 9; v[1] = 1
            v[24] = i == ranges.count - 1 ? 7 : 0 // session_end bzw. manual
            v[25] = 2
            w.write(lap, v)
        }

        let c = common(sum, startT: start, endT: end)
        w.write(session, [
            253: fitTime(end), 254: 0, 0: 8, 1: 1, 2: fitTime(start), 5: 2, 6: 6,
            7: c[7]!, 8: c[8]!, 9: c[9]!, 11: sum.kcal, 14: c[13]!, 15: c[14]!,
            16: sum.avgHr, 17: sum.maxHr, 18: sum.avgCad, 19: sum.maxCad, 20: sum.avgPower, 21: sum.maxPower,
            22: sum.ascent, 25: 0, 26: Double(ranges.count), 28: 0, 34: sum.np,
        ])
        w.write(activity, [253: fitTime(end), 0: Double(sum.timerSec * 1000), 1: 1, 2: 0, 3: 26, 4: 1,
                           5: fitTime(end) + Double(tzOffsetMin * 60)])
        return w.finish()
    }
}
