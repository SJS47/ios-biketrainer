import XCTest
@testable import TrainerCore

final class CoreTests: XCTestCase {
    func testZwiftClickV2Plus() {
        // Feld 1 (Key 0x08), Wert mit Bit 0x1000 = 0 (gedrückt), Rest 1
        let v: UInt64 = 0xffff & ~0x1000
        var bytes: [UInt8] = [0x23, 0x08]
        var x = v
        repeat { var b = UInt8(x & 0x7f); x >>= 7; if x != 0 { b |= 0x80 }; bytes.append(b) } while x != 0
        let m = ZwiftProtocol.parseButtons(Data(bytes))
        XCTAssertEqual(m, .plus)
        XCTAssertEqual(m?.label, "Plus")
    }

    func testZwiftClickV2None() {
        let bytes: [UInt8] = [0x23, 0x08, 0xff, 0xff, 0x03]
        XCTAssertEqual(ZwiftProtocol.parseButtons(Data(bytes)), [])
    }

    func testZwiftClickV1() {
        // Feld 1 = 0 (Plus gedrückt), Feld 2 = 1
        XCTAssertEqual(ZwiftProtocol.parseButtons(Data([0x37, 0x08, 0x00, 0x10, 0x01])), .plus)
        XCTAssertEqual(ZwiftProtocol.parseButtons(Data([0x37, 0x08, 0x01, 0x10, 0x00])), .minus)
        XCTAssertNil(ZwiftProtocol.parseButtons(Data([0x15, 0x01])))
        XCTAssertTrue(ZwiftProtocol.isKeepAlive(Data([0x19])))
    }

    func testZwiftDetection() {
        XCTAssertTrue(ZwiftProtocol.looksLikeZwift(name: "Zwift Click", manufacturerData: nil))
        XCTAssertTrue(ZwiftProtocol.looksLikeZwift(name: nil, manufacturerData: Data([0x4a, 0x09, 0x09])))
        XCTAssertFalse(ZwiftProtocol.looksLikeZwift(name: "D100", manufacturerData: Data([0x01, 0x02])))
    }

    func testHandshake() {
        XCTAssertEqual(ZwiftProtocol.handshake, [0x52, 0x69, 0x64, 0x65, 0x4f, 0x6e, 0x02, 0x03])
    }

    func testIndoorBikeData() {
        // Flags: Tempo vorhanden (Bit0=0), Kadenz (0x04), Leistung (0x40), Puls (0x200)
        let flags: UInt16 = 0x0004 | 0x0040 | 0x0200
        let bytes: [UInt8] = [UInt8(flags & 0xff), UInt8(flags >> 8), 0xc4, 0x09, 0xb4, 0x00, 0xfa, 0x00, 0x8c]
        let d = FTMS.parseBikeData(Data(bytes))
        XCTAssertEqual(d.speedKmh, 25.0)
        XCTAssertEqual(d.cadence, 90)
        XCTAssertEqual(d.power, 250)
        XCTAssertEqual(d.hr, 140)
        // gekürzt: nur Flags und Tempo
        let short = FTMS.parseBikeData(Data(bytes.prefix(4)))
        XCTAssertEqual(short.speedKmh, 25.0)
        XCTAssertNil(short.power)
        // negative Leistung
        let neg = FTMS.parseBikeData(Data([0x41, 0x00, 0xf6, 0xff]))
        XCTAssertNil(neg.speedKmh)
        XCTAssertEqual(neg.power, -10)
    }

    func testFtmsCommands() {
        XCTAssertEqual(FTMS.setTargetPower(250), [0x05, 0xfa, 0x00])
        XCTAssertEqual(FTMS.setTargetPower(-5), [0x05, 0, 0])
        // wie in der Web-App: 3,5 % -> 350 = 0x015e, Crr 0,004 -> 40, CdA 0,32 -> 19
        XCTAssertEqual(FTMS.setSimulation(gradePct: 3.5, crr: 0.004, cda: 0.32), [0x11, 0, 0, 0x5e, 0x01, 40, 19])
        // −2 % -> −200 -> 0xff38
        XCTAssertEqual(FTMS.setSimulation(gradePct: -2, crr: 0.004, cda: 0.32), [0x11, 0, 0, 0x38, 0xff, 40, 19])
        XCTAssertEqual(FTMS.parseResponse(Data([0x80, 0x05, 0x01]))?.result, 1)
        let f = FTMS.parseFeature(Data([0, 0, 0, 0, 0x08, 0x20, 0, 0]))
        XCTAssertEqual(f?.power, true)
        XCTAssertEqual(f?.sim, true)
        XCTAssertEqual(FTMS.parsePowerRange(Data([0, 0, 0x58, 0x02, 1, 0]))?.max, 600)
    }

    func testHeartRate() {
        XCTAssertEqual(HeartRateProtocol.parse(Data([0x00, 72])), 72)
        XCTAssertEqual(HeartRateProtocol.parse(Data([0x01, 0x2c, 0x01])), 300)
        XCTAssertNil(HeartRateProtocol.parse(Data([0x01, 0x2c])))
    }

    func testPhysics() {
        let s = RiderSetup()
        // Gang 10 entspricht 2,04; Grundübersetzung 40/14 = 2,857
        let v = Physics.virtualSpeed(speedKmh: 30, cadence: 90, gear: 10, setup: s)
        XCTAssertEqual(v, 30 / 3.6 * 2.04 / (40.0 / 14), accuracy: 1e-9)
        XCTAssertEqual(Physics.virtualSpeed(speedKmh: nil, cadence: 60, gear: 1, setup: s), 0.75 * 2.105, accuracy: 1e-9)
        XCTAssertEqual(Physics.virtualSpeed(speedKmh: 0.2, cadence: 0, gear: 5, setup: s), 0)
        XCTAssertEqual(Physics.targetPower(mode: .gears, ergTarget: 150, speed: 0.3, slopePct: 0, setup: s), 0)
        XCTAssertEqual(Physics.targetPower(mode: .erg, ergTarget: 9999, speed: 5, slopePct: 0, setup: s), 600)
        let p = Physics.powerForSpeed(10, slopePct: 0, setup: s)
        XCTAssertEqual(p, 10 * (85 * 9.81 * 0.004 + 0.5 * 1.2 * 0.32 * 100), accuracy: 1e-9)
    }

    func testZones() {
        let b = HRZones.band(enabled: true, choice: .z2, hrMax: 190, lo: 0, hi: 0)!
        XCTAssertEqual(b.lo, 114); XCTAssertEqual(b.hi, 133); XCTAssertEqual(b.name, "Zone 2")
        XCTAssertEqual(HRZones.state(b, hr: 140), .high)
        XCTAssertEqual(HRZones.state(b, hr: nil), .nodata)
        XCTAssertEqual(HRZones.state(nil, hr: 140), .off)
        let c = HRZones.band(enabled: true, choice: .custom, hrMax: 190, lo: 150, hi: 120)!
        XCTAssertEqual(c.lo, 120); XCTAssertEqual(c.hi, 150)
        XCTAssertEqual(IntensityZones.power(150, ftp: 250), 2)
        XCTAssertEqual(IntensityZones.power(400, ftp: 250), 6)
        XCTAssertEqual(IntensityZones.heartRate(171, hrMax: 190), 5)
    }

    func testZoneAlarm() {
        var a = ZoneAlarm()
        XCTAssertNil(a.tick(now: 0, state: .high, riding: true, delay: 10, repeatEvery: 30))
        XCTAssertNil(a.tick(now: 9, state: .high, riding: true, delay: 10, repeatEvery: 30))
        XCTAssertEqual(a.tick(now: 10, state: .high, riding: true, delay: 10, repeatEvery: 30), .high)
        XCTAssertNil(a.tick(now: 20, state: .high, riding: true, delay: 10, repeatEvery: 30))
        XCTAssertEqual(a.tick(now: 40, state: .high, riding: true, delay: 10, repeatEvery: 30), .high)
        XCTAssertNil(a.tick(now: 41, state: .ok, riding: true, delay: 10, repeatEvery: 30))
        XCTAssertNil(a.tick(now: 60, state: .low, riding: false, delay: 0, repeatEvery: 30))
    }

    func testAutoPause() {
        var l = AutoPauseLogic()
        XCTAssertNil(l.update(now: 0, pedaling: true, state: .none, autoStart: true, autoPause: true))
        XCTAssertNil(l.update(now: 2, pedaling: true, state: .none, autoStart: true, autoPause: true))
        XCTAssertEqual(l.update(now: 3, pedaling: true, state: .none, autoStart: true, autoPause: true), .start)
        XCTAssertNil(l.update(now: 10, pedaling: false, state: .recording, autoStart: true, autoPause: true))
        XCTAssertEqual(l.update(now: 15, pedaling: false, state: .recording, autoStart: true, autoPause: true), .pause)
        XCTAssertNil(l.update(now: 16, pedaling: true, state: .autoPaused, autoStart: true, autoPause: true))
        XCTAssertEqual(l.update(now: 18, pedaling: true, state: .autoPaused, autoStart: true, autoPause: true), .resume)
        XCTAssertNil(l.update(now: 30, pedaling: true, state: .manualPaused, autoStart: true, autoPause: true))
        XCTAssertNil(l.update(now: 40, pedaling: false, state: .recording, autoStart: true, autoPause: false))
        XCTAssertTrue(AutoPauseLogic.isPedaling(cadence: 80, power: 0))
        XCTAssertFalse(AutoPauseLogic.isPedaling(cadence: 0, power: 10))
    }

    func testAutoPauseStartsCountingAtFirstCall() {
        // Fahrt läuft schon (z. B. nach Neustart der App), Trainer liefert noch keine Daten
        var l = AutoPauseLogic()
        XCTAssertNil(l.update(now: 1_800_000_000, pedaling: false, state: .recording, autoStart: false, autoPause: true))
        XCTAssertNil(l.update(now: 1_800_000_002, pedaling: true, state: .recording, autoStart: false, autoPause: true))
        XCTAssertNil(l.update(now: 1_800_000_010, pedaling: true, state: .recording, autoStart: false, autoPause: true))
        var m = AutoPauseLogic()
        XCTAssertNil(m.update(now: 1_800_000_000, pedaling: false, state: .recording, autoStart: false, autoPause: true))
        XCTAssertEqual(m.update(now: 1_800_000_005, pedaling: false, state: .recording, autoStart: false, autoPause: true), .pause)
    }

    func testShiftGuard() {
        var g = ShiftGuard()
        XCTAssertTrue(g.allow(1, now: 1.0))
        XCTAssertFalse(g.allow(1, now: 1.1))
        XCTAssertTrue(g.allow(-1, now: 1.15))
        XCTAssertTrue(g.allow(1, now: 1.5))
    }

    func testRecords() {
        let p = [100, 200, 300, 400, 500, 100]
        let b = Records.bestAverages(p, durations: [1, 2, 5, 10])
        XCTAssertEqual(b[1], 500); XCTAssertEqual(b[2], 450); XCTAssertEqual(b[5], 300); XCTAssertNil(b[10])
        XCTAssertEqual(Records.label(300), "5 min"); XCTAssertEqual(Records.label(5), "5 s")
        let sum = Summary.summarize([])
        func ride(_ id: String, _ bests: [Int: Int], _ t: Int) -> SavedRide {
            SavedRide(id: id, name: id, startedAt: t, summary: sum, laps: [], chart: ChartData(step: 1, p: [], s: [], h: []), bests: bests, zone: nil)
        }
        let old = [ride("a", [60: 300, 1200: 240], 1000), ride("b", [60: 320], 2000)]
        XCTAssertEqual(Records.newRecords([60: 330, 1200: 230, 5: 900], previous: old), [60])
        XCTAssertEqual(Records.estimatedFTP(old, now: 3000), 228)
        XCTAssertNil(Records.estimatedFTP(old, now: 1000 + 91 * 86_400))
    }

    func testRecorder() throws {
        var r = Ride(now: 1000)
        XCTAssertTrue(Recorder.tick(&r, now: 1000, power: 200, cadence: 90, hr: 120, speed: 10, mode: .gears, slope: 5))
        XCTAssertFalse(Recorder.tick(&r, now: 1000, power: 200, cadence: 90, hr: 120, speed: 10, mode: .gears, slope: 5))
        XCTAssertTrue(Recorder.tick(&r, now: 1003, power: 210, cadence: 90, hr: 121, speed: 10, mode: .gears, slope: 5))
        XCTAssertEqual(r.d, 40, accuracy: 1e-9) // 1 s + 3 s
        Recorder.pause(&r, now: 1004, kind: .auto)
        XCTAssertFalse(Recorder.tick(&r, now: 1010, power: 210, cadence: 90, hr: 121, speed: 10, mode: .gears, slope: 5))
        Recorder.resume(&r, now: 1100)
        XCTAssertTrue(Recorder.tick(&r, now: 1100, power: 220, cadence: 90, hr: 122, speed: 10, mode: .erg, slope: 5))
        XCTAssertEqual(r.d, 50, accuracy: 1e-9) // nach Pause zählt 1 s
        XCTAssertNil(r.samples.last?.sl)
        XCTAssertTrue(Recorder.lap(&r, now: 1101))
        XCTAssertFalse(Recorder.lap(&r, now: 1101))
        XCTAssertTrue(Recorder.tick(&r, now: 1101, power: 230, cadence: 90, hr: 122, speed: 10, mode: .erg, slope: 5))
        let (saved, fit) = try Recorder.finish(r, band: HRZones.band(enabled: true, choice: .z1, hrMax: 200, lo: 0, hi: 0), timeZone: TimeZone(identifier: "Europe/Berlin")!)
        XCTAssertEqual(saved.laps.count, 2)
        XCTAssertEqual(saved.summary.timerSec, 4)
        XCTAssertEqual(saved.name, "trainer_1970-01-01_0116")
        XCTAssertEqual(saved.zone?.ok, 0.25)
        XCTAssertEqual(Array(fit[8..<12]), Array(".FIT".utf8))
        let enc = try JSONEncoder().encode(saved)
        XCTAssertEqual(try JSONDecoder().decode(SavedRide.self, from: enc), saved)
    }

    func testDownsample() {
        let s = (0..<1000).map { Sample(t: $0, p: $0 % 300, c: 80, hr: $0 % 50 == 0 ? nil : 130, v: 8, d: Double($0) * 8, alt: 0, sl: 1.5) }
        let c = Downsample.chart(s)
        XCTAssertEqual(c.step, 5)
        XCTAssertEqual(c.p.count, 200)
        XCTAssertEqual(c.s.first ?? nil, 1.5)
    }
}

final class CurveTests: XCTestCase {
    func testCurve() throws {
        var r = Ride(now: 0)
        for i in 0..<400 { Recorder.tick(&r, now: i, power: i < 10 ? 800 : 200, cadence: 90, hr: nil, speed: 8, mode: .gears, slope: 0) }
        let (saved, _) = try Recorder.finish(r, band: nil, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(saved.bests[5], 800)
        XCTAssertEqual(saved.bests[300], 220)
        XCTAssertNil(saved.bests[600])
        let c = Records.bestCurve([saved])
        XCTAssertEqual(c.first?.seconds, 1)
        XCTAssertEqual(c.last?.seconds, 300)
    }
}
