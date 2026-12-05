import Foundation

/// Encodes messages as frames: a 4-byte big-endian length, then the JSON body.
public enum MessageFraming {
    /// The largest body that a frame can have, in bytes.
    public static let maxFrameLength = 64 * 1024

    static let headerLength = 4

    /// Encodes one message as one frame.
    public static func encode(_ message: some Encodable) throws -> Data {
        let body = try JSONEncoder().encode(message)
        var length = UInt32(body.count).bigEndian
        return Data(bytes: &length, count: headerLength) + body
    }
}

/// An error in the received byte stream.
public enum FramingError: Error, Equatable {
    /// The frame header gives a body length larger than ``MessageFraming/maxFrameLength``.
    case frameTooLarge(Int)
    /// The frame body is not a valid message.
    case malformed
}

/// Collects received bytes and returns each complete message.
public struct MessageDecoder<Message: Decodable & Sendable>: Sendable {
    private var buffer = Data()

    public init() {}

    /// Adds received bytes. Returns all messages that are now complete, in order.
    public mutating func append(_ data: Data) throws(FramingError) -> [Message] {
        buffer.append(data)
        var messages: [Message] = []
        while buffer.count >= MessageFraming.headerLength {
            let length = buffer.prefix(MessageFraming.headerLength).reduce(0) { ($0 << 8) | Int($1) }
            guard length <= MessageFraming.maxFrameLength else {
                throw .frameTooLarge(length)
            }
            let frameLength = MessageFraming.headerLength + length
            guard buffer.count >= frameLength else { break }
            let body = buffer.dropFirst(MessageFraming.headerLength).prefix(length)
            do {
                messages.append(try JSONDecoder().decode(Message.self, from: Data(body)))
            } catch {
                throw .malformed
            }
            buffer = Data(buffer.dropFirst(frameLength))
        }
        return messages
    }
}
