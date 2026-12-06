import CryptoKit
import Foundation
import Security
import Synchronization

/// A paired device and its session key.
public struct PairingRecord: Codable, Sendable, Equatable, Identifiable {
    /// The ID of the other device.
    public let id: String
    /// The name of the other device.
    public var name: String
    /// The raw bytes of the session key.
    public let keyData: Data
    public let pairedAt: Date

    public init(id: String, name: String, key: SymmetricKey, pairedAt: Date) {
        self.id = id
        self.name = name
        self.keyData = key.withUnsafeBytes { Data($0) }
        self.pairedAt = pairedAt
    }

    public init(_ result: PairingResult, at date: Date = .now) {
        self.init(id: result.peerID, name: result.peerName, key: result.key, pairedAt: date)
    }

    /// The session key.
    public var key: SymmetricKey { SymmetricKey(data: keyData) }
}

/// An error when the store cannot read its records.
public struct PairingStoreError: Error, Equatable, Sendable {
    public let status: Int32
}

/// Keeps the records of paired devices.
public protocol PairingStore: Sendable {
    /// All records, oldest first. Returns an empty list when the store cannot read them.
    func all() -> [PairingRecord]
    /// All records, oldest first. Throws when the store cannot read a record, so that the caller does not
    /// mistake a read failure for "no paired devices".
    func loadAll() throws(PairingStoreError) -> [PairingRecord]
    /// Adds a record, or replaces the record with the same ID. Throws when the store cannot keep the record.
    func save(_ record: PairingRecord) throws(PairingStoreError)
    func remove(id: String)
}

extension PairingStore {
    public func loadAll() throws(PairingStoreError) -> [PairingRecord] {
        all()
    }

    public func record(id: String) -> PairingRecord? {
        all().first { $0.id == id }
    }
}

/// A store in memory, for tests and previews.
public final class MemoryPairingStore: PairingStore {
    private let records = Mutex<[String: PairingRecord]>([:])

    public init(_ initial: [PairingRecord] = []) {
        records.withLock { dict in
            for record in initial { dict[record.id] = record }
        }
    }

    public func all() -> [PairingRecord] {
        records.withLock { $0.values.sorted { $0.pairedAt < $1.pairedAt } }
    }

    public func save(_ record: PairingRecord) throws(PairingStoreError) {
        records.withLock { $0[record.id] = record }
    }

    public func remove(id: String) {
        _ = records.withLock { $0.removeValue(forKey: id) }
    }
}

/// A store in the Keychain. Each record is one generic password item: the account is the peer ID,
/// and the data is the record as JSON. Items stay on this device.
public final class KeychainPairingStore: PairingStore {
    public static let defaultService = "me.shengtuo.macremote.pairing"

    private let service: String

    public init(service: String = defaultService) {
        self.service = service
    }

    public func all() -> [PairingRecord] {
        (try? loadAll()) ?? []
    }

    public func loadAll() throws(PairingStoreError) -> [PairingRecord] {
        // The macOS file keychain cannot return the data of many items in one query (errSecParam).
        // Thus list the accounts first, then read each item.
        var query = baseQuery
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        query[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let items = result as? [[String: Any]] else {
            throw PairingStoreError(status: status)
        }
        var records: [PairingRecord] = []
        for account in items.compactMap({ $0[kSecAttrAccount as String] as? String }) {
            records.append(try read(account: account))
        }
        return records.sorted { $0.pairedAt < $1.pairedAt }
    }

    private func read(account: String) throws(PairingStoreError) -> PairingRecord {
        var query = baseQuery
        query[kSecAttrAccount as String] = account
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            throw PairingStoreError(status: status)
        }
        guard let record = try? JSONDecoder().decode(PairingRecord.self, from: data) else {
            throw PairingStoreError(status: errSecDecode)
        }
        return record
    }

    /// Replaces the item of the record in place, or adds it. A failed save keeps the old record.
    public func save(_ record: PairingRecord) throws(PairingStoreError) {
        guard let data = try? JSONEncoder().encode(record) else { throw PairingStoreError(status: errSecParam) }
        var query = baseQuery
        query[kSecAttrAccount as String] = record.id
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            query.merge(attributes) { _, new in new }
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw PairingStoreError(status: status) }
    }

    public func remove(id: String) {
        var query = baseQuery
        query[kSecAttrAccount as String] = id
        SecItemDelete(query as CFDictionary)
    }

    /// Removes all records of this store's service.
    public func removeAll() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
    }
}
