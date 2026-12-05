import CoreGraphics

/// The presenter tool state of a session on the Mac: the tool on the overlay, its size and the pointer position.
public struct PresenterState: Sendable, Equatable {
    /// The range of size levels.
    public static let levelRange = 0...9
    /// The size level of a tool that the user did not change.
    public static let defaultLevel = 4

    /// The tool on the overlay, or `nil` when no tool shows.
    public private(set) var tool: PresenterTool?
    /// True when the tool stays on after the user lifts the thumb.
    public private(set) var locked = false
    /// The size level of each tool.
    public private(set) var sizeLevels: [PresenterTool: Int]
    /// The overlay pointer, in global display coordinates (origin at the top left of the main display).
    public private(set) var pointer: CGPoint = .zero
    /// A count that rises each time the pointer jumps (a recenter). The overlay draws a jump at once, with no
    /// glide.
    public private(set) var jumps = 0
    /// A count that rises with each motion message, also one that does not move the pointer. The overlay uses it to
    /// tell a still hand from a Wi-Fi stall.
    public private(set) var moves = 0

    public init(sizeLevels: [PresenterTool: Int] = [:]) {
        self.sizeLevels = sizeLevels.mapValues(Self.clamp)
    }

    /// The size level of a tool.
    public func sizeLevel(_ tool: PresenterTool) -> Int {
        sizeLevels[tool] ?? Self.defaultLevel
    }

    /// Shows a tool, or hides it with `nil`.
    public mutating func apply(tool: PresenterTool?, locked: Bool) {
        self.tool = tool
        self.locked = tool != nil && locked
    }

    /// Changes the size level of a tool. The level stays in ``levelRange``. `steps` comes from the network, so a
    /// very large value must not overflow.
    public mutating func resize(_ tool: PresenterTool, steps: Int) {
        let span = levelRangeSpan
        sizeLevels[tool] = Self.clamp(sizeLevel(tool) + min(max(steps, -span), span))
    }

    private var levelRangeSpan: Int { Self.levelRange.upperBound - Self.levelRange.lowerBound }

    /// Sets the size level of a tool. The level stays in ``levelRange``.
    public mutating func setSizeLevel(_ tool: PresenterTool, to level: Int) {
        sizeLevels[tool] = Self.clamp(level)
    }

    /// Moves the pointer. The pointer stays in `bounds`.
    public mutating func movePointer(dx: Double, dy: Double, in bounds: CGRect) {
        moves &+= 1
        pointer = CGPoint(
            x: min(max(pointer.x + dx, bounds.minX), bounds.maxX),
            y: min(max(pointer.y + dy, bounds.minY), bounds.maxY))
    }

    /// Moves the pointer to the center of `bounds`.
    public mutating func recenter(in bounds: CGRect) {
        pointer = CGPoint(x: bounds.midX, y: bounds.midY)
        jumps &+= 1
    }

    /// Hides the tool at the end of a session. Sizes and the pointer stay.
    public mutating func reset() {
        tool = nil
        locked = false
    }

    private static func clamp(_ level: Int) -> Int {
        min(max(level, levelRange.lowerBound), levelRange.upperBound)
    }
}
