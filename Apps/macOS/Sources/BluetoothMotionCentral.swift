import CoreBluetooth
import MacRemoteKit
import os

/// Receives the motion packets of one session over Bluetooth LE, as a second link next to UDP.
///
/// The central connects only to a phone that advertises the Bluetooth name of the session. Each notification is one
/// sealed motion packet. When Bluetooth is off or not allowed, nothing happens and motion uses Wi-Fi only.
///
/// CoreBluetooth calls the delegate on the main queue, and the app uses this object on the main thread only.
final class BluetoothMotionCentral: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate, @unchecked Sendable {
    /// A truncated advertised name must have at least this many characters to count as a match.
    private static let minimumNameMatch = 8

    private let log = Logger(subsystem: "me.shengtuo.macremote", category: "bluetooth")
    private let name: String
    private let onSubscribed: @MainActor () -> Void
    private let onPacket: @MainActor (Data) -> Void
    private let service = CBUUID(string: BluetoothMotion.serviceUUID)
    private let characteristic = CBUUID(string: BluetoothMotion.characteristicUUID)
    private var manager: CBCentralManager?
    private var peripheral: CBPeripheral?

    /// - Parameters:
    ///   - onSubscribed: Called after each subscription, also after a reconnect. The phone then waits for a new
    ///     confirmation.
    ///   - onPacket: Called with each notification value.
    init(
        name: String, onSubscribed: @escaping @MainActor () -> Void, onPacket: @escaping @MainActor (Data) -> Void
    ) {
        self.name = name
        self.onSubscribed = onSubscribed
        self.onPacket = onPacket
        super.init()
        // With Bluetooth off, motion uses Wi-Fi only: no system alert.
        manager = CBCentralManager(
            delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    /// Stops the scan and the connection. Call it at session end. After this, no packet comes out.
    func stop() {
        if let peripheral {
            peripheral.delegate = nil
            manager?.cancelPeripheralConnection(peripheral)
        }
        peripheral = nil
        manager?.stopScan()
        manager?.delegate = nil
        manager = nil
    }

    /// The phone advertises the name in the scan response, which can come in a later report. Thus the scan
    /// allows duplicates until a phone with the session name shows.
    private func scan() {
        guard let manager, manager.state == .poweredOn else { return }
        manager.scanForPeripherals(
            withServices: [service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func matches(_ advertisedName: String?) -> Bool {
        guard let advertisedName, advertisedName.count >= Self.minimumNameMatch else { return false }
        return name.hasPrefix(advertisedName)
    }

    // MARK: CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            scan()
        } else {
            peripheral = nil
        }
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any],
        rssi: NSNumber
    ) {
        guard self.peripheral == nil,
            matches(advertisementData[CBAdvertisementDataLocalNameKey] as? String)
        else { return }
        central.stopScan()
        self.peripheral = peripheral
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices([service])
    }

    func centralManager(
        _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?
    ) {
        reconnect()
    }

    func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?
    ) {
        log.notice("Bluetooth motion link lost")
        reconnect()
    }

    // MARK: CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        for service in peripheral.services ?? [] where service.uuid == self.service {
            peripheral.discoverCharacteristics([characteristic], for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?
    ) {
        for characteristic in service.characteristics ?? [] where characteristic.uuid == self.characteristic {
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard manager != nil, characteristic.isNotifying else { return }
        log.notice("Bluetooth motion link ready")
        MainActor.assumeIsolated { onSubscribed() }
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        guard manager != nil, let value = characteristic.value else { return }
        MainActor.assumeIsolated { onPacket(value) }
    }

    private func reconnect() {
        if let peripheral { peripheral.delegate = nil }
        peripheral = nil
        scan()
    }
}
