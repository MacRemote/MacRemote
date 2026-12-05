import CoreBluetooth
import MacRemoteKit
import os

/// Sends the sealed motion packets of one session as Bluetooth LE notifications, as a second link next to UDP.
///
/// The phone advertises the motion service with the Bluetooth name of the session. The Mac of the session connects
/// and subscribes. Any nearby device can subscribe, so the link counts only after the Mac confirms it over the TLS
/// session (``confirm()``). When Bluetooth is off or not allowed, nothing happens and motion uses Wi-Fi only.
///
/// CoreBluetooth calls the delegate on the main queue, and the app uses this object on the main thread only.
final class BluetoothMotionPeripheral: NSObject, CBPeripheralManagerDelegate, @unchecked Sendable {
    private let log = Logger(subsystem: "me.shengtuo.macremote", category: "bluetooth")
    private let name: String
    private var manager: CBPeripheralManager?
    private let characteristic = CBMutableCharacteristic(
        type: CBUUID(string: BluetoothMotion.characteristicUUID), properties: [.notify], value: nil,
        permissions: [.readable])

    /// The centrals that subscribed and can get one packet in one notification.
    private var subscribers: Set<UUID> = []
    private var isConfirmed = false
    /// The newest packet that the full send queue refused.
    private var pending = PendingPacket()

    /// True when the Mac confirmed the link and it is still subscribed.
    var isReady: Bool { isConfirmed && !subscribers.isEmpty }

    init(name: String) {
        self.name = name
        super.init()
        // With Bluetooth off, motion uses Wi-Fi only: no system alert.
        manager = CBPeripheralManager(
            delegate: self, queue: .main, options: [CBPeripheralManagerOptionShowPowerAlertKey: false])
    }

    /// Sends one packet. When the send queue is full, the phone keeps the newest packet and sends it when the queue
    /// has room, so that the last packet of a hold arrives.
    func send(_ packet: Data) {
        guard !subscribers.isEmpty, let manager else { return }
        let characteristic = characteristic
        pending.send(packet) { manager.updateValue($0, for: characteristic, onSubscribedCentrals: nil) }
    }

    /// The Mac confirmed that its packets arrive. The phone stops the advertising, so no other device connects.
    func confirm() {
        guard !subscribers.isEmpty else { return }
        isConfirmed = true
        manager?.stopAdvertising()
    }

    /// Stops the advertising and removes the service. Call it at session end.
    func stop() {
        subscribers = []
        isConfirmed = false
        pending.clear()
        manager?.stopAdvertising()
        manager?.removeAllServices()
        manager?.delegate = nil
        manager = nil
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard peripheral.state == .poweredOn else {
            subscribers = []
            isConfirmed = false
            pending.clear()
            return
        }
        let service = CBMutableService(type: CBUUID(string: BluetoothMotion.serviceUUID), primary: true)
        service.characteristics = [characteristic]
        peripheral.removeAllServices()
        peripheral.add(service)
        advertise(peripheral)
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
        subscribers.insert(central.identifier)
        log.notice("Bluetooth motion link subscribed")
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic
    ) {
        subscribers.remove(central.identifier)
        if subscribers.isEmpty { pending.clear() }
        // The phone cannot tell which subscriber the Mac was. It waits for a new confirmation, and advertises
        // again so that the Mac can connect again, for example after the phone went out of range.
        isConfirmed = false
        advertise(peripheral)
    }

    /// The send queue has room again.
    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        guard !subscribers.isEmpty else { return }
        let characteristic = characteristic
        pending.retry { peripheral.updateValue($0, for: characteristic, onSubscribedCentrals: nil) }
    }

    private func advertise(_ peripheral: CBPeripheralManager) {
        guard peripheral.state == .poweredOn, !peripheral.isAdvertising else { return }
        peripheral.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: BluetoothMotion.serviceUUID)],
            CBAdvertisementDataLocalNameKey: name,
        ])
    }
}
