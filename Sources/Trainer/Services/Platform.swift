import Foundation
import Security
import UIKit
import Combine

// MARK: - Schlüsselbund (für den Home-Assistant-Token)

enum Keychain {
    private static let service = "trainer.homeassistant"

    static func read(_ account: String) -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func write(_ account: String, _ value: String) -> Bool {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return true }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}

// MARK: - Protokoll

final class AppLog: ObservableObject {
    static let shared = AppLog()
    @Published private(set) var lines: [String] = []
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    func add(_ msg: String) {
        let line = "\(formatter.string(from: Date()))  \(msg)"
        FileHandle.standardError.write(Data((line + "\n").utf8))
        let apply = { [weak self] in
            guard let self else { return }
            self.lines.append(line)
            if self.lines.count > 600 { self.lines.removeFirst(self.lines.count - 600) }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    var text: String { lines.joined(separator: "\n") }
}

func log(_ msg: String) { AppLog.shared.add(msg) }

// MARK: - Haptik

final class Haptics {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let note = UINotificationFeedbackGenerator()
    var enabled = true

    func prepare() {
        guard enabled else { return }
        rigid.prepare(); soft.prepare(); heavy.prepare()
    }

    /// Schwerer schalten: kurzer, harter Klick.
    func shiftUp() {
        guard enabled else { return }
        rigid.impactOccurred(intensity: 0.9)
        rigid.prepare()
    }

    /// Leichter schalten: weicher Klick.
    func shiftDown() {
        guard enabled else { return }
        soft.impactOccurred(intensity: 0.8)
        soft.prepare()
    }

    /// Kleinster oder größter Gang erreicht: doppelter Anschlag.
    func endStop() {
        guard enabled else { return }
        heavy.impactOccurred(intensity: 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [heavy] in heavy.impactOccurred(intensity: 0.7) }
    }

    func tick() {
        guard enabled else { return }
        light.impactOccurred(intensity: 0.6)
    }

    func alert(high: Bool) {
        guard enabled else { return }
        note.notificationOccurred(high ? .error : .warning)
    }

    func success() {
        guard enabled else { return }
        note.notificationOccurred(.success)
    }
}
