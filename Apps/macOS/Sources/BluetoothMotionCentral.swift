import CoreBluetooth
import MacRemoteKit
import os

/// Receives the motion packets of one session over Bluetooth LE, as a second link next to UDP.
///
/// The central connects only to a phone that advertises the Bluetooth name of the session. Each notification is one
/// sealed motion packet. When Bluetooth is off or not allowed, nothing happens and motion uses Wi-Fi only. When a
/// setup step fails or the connection closes, the central scans again after a wait (``BluetoothLinkSetup``).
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
    private var setup = BluetoothLinkSetup()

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
        let service = error == nil ? peripheral.services?.first { $0.uuid == self.service } : nil
        switch setup.servicesDiscovered(found: service != nil) {
        case .discoverCharacteristic:
            if let service { peripheral.discoverCharacteristics([characteristic], for: service) }
        default:
            disconnect(peripheral, reason: "no motion service")
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?
    ) {
        let characteristic =
            error == nil ? service.characteristics?.first { $0.uuid == self.characteristic } : nil
        switch setup.characteristicDiscovered(found: characteristic != nil) {
        case .subscribe:
            if let characteristic { peripheral.setNotifyValue(true, for: characteristic) }
        default:
            disconnect(peripheral, reason: "no motion characteristic")
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard manager != nil else { return }
        switch setup.subscriptionChanged(isNotifying: error == nil && characteristic.isNotifying) {
        case .ready:
            log.notice("Bluetooth motion link ready")
            MainActor.assumeIsolated { onSubscribed() }
        default:
            disconnect(peripheral, reason: "subscription failed")
        }
    }

    /// The phone removed the motion service, for example after Bluetooth restarted on the phone.
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        if invalidatedServices.contains(where: { $0.uuid == service }) {
            disconnect(peripheral, reason: "motion service removed")
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        guard manager != nil, let value = characteristic.value else { return }
        MainActor.assumeIsolated { onPacket(value) }
    }

    /// Closes the connection. `didDisconnectPeripheral` then starts the next scan.
    private func disconnect(_ peripheral: CBPeripheral, reason: String) {
        log.notice("Bluetooth motion link setup failed: \(reason, privacy: .public)")
        manager?.cancelPeripheralConnection(peripheral)
    }

    private func reconnect() {
        if let peripheral { peripheral.delegate = nil }
        peripheral = nil
        let delay = setup.connectionLost().components
        let seconds = Double(delay.seconds) + Double(delay.attoseconds) / 1e18
        // After `stop()`, `scan()` does nothing: the manager is gone.
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.scan() }
    }
}
