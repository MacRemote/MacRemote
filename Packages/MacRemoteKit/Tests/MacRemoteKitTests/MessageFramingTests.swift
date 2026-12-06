import Foundation
import Testing

@testable import MacRemoteKit

struct MessageFramingTests {
    private let samples: [RemoteMessage] = [
        .hello(protocolVersion: 1, deviceID: "phone", deviceName: "iPhone", proof: Data(repeating: 3, count: 32)),
        .motion(Data([1, 2, 3])),
        .motionSetup(port: 50000, token: Data(count: 8), salt: Data(count: 32)),
        .motionReady,
        .bluetoothReady,
        .command(id: 1, .click(.left)),
        .command(id: 2, .slide(.next)),
        .command(id: 3, .slide(.previous)),
        .command(id: 4, .blackScreen),
        .command(id: UInt32.max, .recenter),
        .command(id: 5, .doubleClick),
        .command(id: 6, .click(.right)),
        .button(.left, down: true),
        .button(.left, down: false),
        .scroll(dy: -12.5),
        .mode(.presenter),
        .mode(.airMouse),
        .tool(.laser, locked: false),
        .tool(.spotlight, locked: true),
        .tool(nil, locked: false),
        .resize(.spotlight, steps: -2),
        .result(id: 7, failure: nil),
        .result(id: 8, failure: "Accessibility access is off on the Mac."),
        .welcome(macName: "Mac"),
        .inUse(byDeviceName: "Other"),
        .released(toDeviceName: "Ana's iPhone"),
    ]

    private func header(_ length: Int) -> Data {
        withUnsafeBytes(of: UInt32(length).bigEndian) { Data($0) }
    }

    @Test func roundTripsEveryCase() throws {
        for message in samples {
            var decoder = MessageDecoder<RemoteMessage>()
            let decoded = try decoder.append(MessageFraming.encode(message))
            #expect(decoded == [message])
        }
    }

    @Test func decodesSplitFrames() throws {
        let first = RemoteMessage.motion(Data([3, 4]))
        let second = RemoteMessage.command(id: 2, .slide(.next))
        let bytes = try MessageFraming.encode(first) + MessageFraming.encode(second)
        var decoder = MessageDecoder<RemoteMessage>()
        var collected: [RemoteMessage] = []
        for byte in bytes {
            collected += try decoder.append(Data([byte]))
        }
        #expect(collected == [first, second])
    }

    @Test func decodesTwoFramesInOneChunk() throws {
        let first = RemoteMessage.command(id: 1, .click(.left))
        let second = RemoteMessage.command(id: 3, .slide(.previous))
        var decoder = MessageDecoder<RemoteMessage>()
        let decoded = try decoder.append(MessageFraming.encode(first) + MessageFraming.encode(second))
        #expect(decoded == [first, second])
    }

    @Test func rejectsOversizedFrame() {
        var decoder = MessageDecoder<RemoteMessage>()
        let length = MessageFraming.maxFrameLength + 1
        #expect(throws: FramingError.frameTooLarge(65537)) {
            try decoder.append(header(length))
        }
    }

    @Test func rejectsMalformedJSON() {
        var decoder = MessageDecoder<RemoteMessage>()
        let body = Data("not json".utf8)
        #expect(throws: FramingError.malformed) {
            try decoder.append(header(body.count) + body)
        }
    }
}
