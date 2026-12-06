import CryptoKit
import Foundation
import Testing

@testable import MacRemoteKit

private func record(_ id: String, name: String = "Device", at seconds: TimeInterval = 0, byte: UInt8 = 1)
    -> PairingRecord
{
    PairingRecord(
        id: id, name: name, key: SymmetricKey(data: Data(repeating: byte, count: 32)),
        pairedAt: Date(timeIntervalSince1970: seconds))
}

private func exercise(_ store: some PairingStore) throws {
    #expect(store.all().isEmpty)
    try store.save(record("b", at: 20))
    try store.save(record("a", at: 10))
    #expect(store.all().map(\.id) == ["a", "b"])

    try store.save(record("a", name: "Renamed", at: 10, byte: 9))
    #expect(store.all().count == 2)
    #expect(store.record(id: "a")?.name == "Renamed")
    #expect(store.record(id: "a")?.keyData == Data(repeating: 9, count: 32))

    store.remove(id: "a")
    #expect(store.all().map(\.id) == ["b"])
    #expect(store.record(id: "a") == nil)
    store.remove(id: "b")
    #expect(store.all().isEmpty)
}

@Test func memoryStore() throws {
    try exercise(MemoryPairingStore())
}

@Test func keychainStore() throws {
    let store = KeychainPairingStore(service: "me.shengtuo.macremote.tests.\(UUID().uuidString)")
    defer { store.removeAll() }
    try exercise(store)
}

@Test func recordKeyRoundTrip() {
    let key = SymmetricKey(data: Data(repeating: 5, count: 32))
    let r = PairingRecord(id: "x", name: "X", key: key, pairedAt: .now)
    #expect(r.key.withUnsafeBytes { Data($0) } == Data(repeating: 5, count: 32))
}

@Test func deviceIdentityIsStable() throws {
    let suite = "me.shengtuo.macremote.tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = DeviceIdentity.id(in: defaults)
    #expect(UUID(uuidString: first) != nil)
    #expect(DeviceIdentity.id(in: defaults) == first)
    #expect(DeviceIdentity.id(in: defaults, key: "macID") != first)
}

@Test func keychainLoadAllOfAnEmptyServiceIsEmpty() throws {
    let store = KeychainPairingStore(service: "me.shengtuo.macremote.tests.\(UUID().uuidString)")
    #expect(try store.loadAll().isEmpty)
}
