import Foundation
import Testing

@testable import MacRemoteKit

struct MessageFramingTests {
    private let samples: [RemoteMessage] = [
        .hello(protocolVersion: 1, deviceID: "phone", deviceName: "iPhone"),
        .pointerDelta(dx: 1.5, dy: -2),
        .click(.left),
        .slide(.next),
        .slide(.previous),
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
        let first = RemoteMessage.pointerDelta(dx: 3, dy: 4)
        let second = RemoteMessage.slide(.next)
        let bytes = try MessageFraming.encode(first) + MessageFraming.encode(second)
        var decoder = MessageDecoder<RemoteMessage>()
        var collected: [RemoteMessage] = []
        for byte in bytes {
            collected += try decoder.append(Data([byte]))
        }
        #expect(collected == [first, second])
    }

    @Test func decodesTwoFramesInOneChunk() throws {
        let first = RemoteMessage.click(.left)
        let second = RemoteMessage.slide(.previous)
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
