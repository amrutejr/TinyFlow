import Foundation

struct FnGesture {
    enum Mode: Equatable { case hold, handsFree }
    enum Action: Equatable { case start(Mode), finish, discard }
    private enum Phase { case idle, pressed, held, lockedDown, locked, stopping }
    private var phase = Phase.idle
    private var lastTap: TimeInterval?
    private var pressedAt: TimeInterval = 0
    static let holdDelay: TimeInterval = 0.16
    var waiting: Bool { phase == .pressed }
    var active: Bool { phase != .idle }
    var pendingTap: Bool { lastTap != nil }

    mutating func press(at time: TimeInterval) -> Action? {
        if phase == .locked { phase = .stopping; return nil }
        guard phase == .idle else { return nil }
        defer { lastTap = nil }
        if let lastTap, (0...0.36).contains(time - lastTap) {
            phase = .lockedDown
            return .start(.handsFree)
        }
        pressedAt = time
        phase = .pressed
        return nil
    }

    mutating func held() -> Action? {
        guard phase == .pressed else { return nil }
        phase = .held
        return .start(.hold)
    }

    mutating func release(at time: TimeInterval) -> Action? {
        switch phase {
        case .pressed:
            phase = .idle
            if time - pressedAt < 0.25 { lastTap = time }
        case .held, .stopping:
            phase = .idle
            return .finish
        case .lockedDown: phase = .locked
        default: break
        }
        return nil
    }

    mutating func chord() -> Action? {
        lastTap = nil
        switch phase {
        case .pressed: phase = .idle
        case .held: phase = .idle; return .discard
        case .stopping: phase = .lockedDown
        default: break
        }
        return nil
    }
}
