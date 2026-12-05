import CoreBluetooth
import MacRemoteKit
import os

/// Sends the sealed motion packets of one session as Bluetooth LE notifications, as a second link next to UDP.
///
/// The phone advertises the motion service with the Bluetooth name of the session. The Mac of the session connects
/// and subscribes. When Bluetooth is off or not allowed, nothing happens and motion uses Wi-Fi only.
///
/// CoreBluetooth calls the delegate on the main queue, and the app uses this object on the main thread only.
final class BluetoothMotionPeripheral: NSObject, CBPeripheralManagerDelegate, @unchecked Sendable {
    private let log = Logger(subsystem: "me.shengtuo.macremote", category: "bluetooth")
    private let name: String
    private var manager: CBPeripheralManager?
    private let characteristic = CBMutableCharacteristic(
        type: CBUUID(string: BluetoothMotion.characteristicUUID), properties: [.notify], value: nil,
        permissions: [.readable])

    /// True when a Mac subscribed and one notification can carry one packet.
    private(set) var isReady = false

    init(name: String) {
        self.name = name
        super.init()
        manager = CBPeripheralManager(delegate: self, queue: .main)
    }

    /// Sends one packet. When the send queue is full, the packet is dropped: UDP or a later packet carries the
    /// totals.
    func send(_ packet: Data) {
        guard isReady, let manager else { return }
        _ = manager.updateValue(packet, for: characteristic, onSubscribedCentrals: nil)
    }

    /// Stops the advertising and removes the service. Call it at session end.
    func stop() {
        isReady = false
        manager?.stopAdvertising()
        manager?.removeAllServices()
        manager?.delegate = nil
        manager = nil
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard peripheral.state == .poweredOn else {
            isReady = false
            return
        }
        let service = CBMutableService(type: CBUUID(string: BluetoothMotion.serviceUUID), primary: true)
        service.characteristics = [characteristic]
        peripheral.removeAllServices()
        peripheral.add(service)
        peripheral.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: BluetoothMotion.serviceUUID)],
            CBAdvertisementDataLocalNameKey: name,
        ])
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic
    ) {
        let length = central.maximumUpdateValueLength
        guard length >= BluetoothMotion.minimumUpdateLength else {
            log.notice("Bluetooth link too small for a motion packet: \(length) bytes")
            return
        }
        peripheral.setDesiredConnectionLatency(.low, for: central)
        peripheral.stopAdvertising()
        isReady = true
        log.notice("Bluetooth motion link ready")
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic
    ) {
        isReady = false
        // The Mac can connect again, for example after the phone went out of range.
        if peripheral.state == .poweredOn, !peripheral.isAdvertising {
            peripheral.startAdvertising([
                CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: BluetoothMotion.serviceUUID)],
                CBAdvertisementDataLocalNameKey: name,
            ])
        }
    }
}
