import Foundation

/// A short, bounded history of captured levels, shared by the meeting and pin.
/// Missing input ages into silence rather than keeping old activity on screen.
struct AudioLevelHistory: Equatable {
    enum Source {
        case microphone
        case computer
    }

    static let capacity = 28
    static let interval: TimeInterval = 0.1
    static let staleTolerance: TimeInterval = 0.25

    private(set) var microphone = [Float](repeating: 0, count: capacity)
    private(set) var computer = [Float](repeating: 0, count: capacity)
    private(set) var updatedAt: Date?

    mutating func append(microphone: Float, computer: Float, at date: Date = .now) {
        if let updatedAt {
            guard date >= updatedAt else { return }
            let gap = date.timeIntervalSince(updatedAt)
            if gap > Self.staleTolerance {
                let missing = Int(min(Double(Self.capacity), max(0, gap / Self.interval - 1)))
                self.microphone = Self.shift(self.microphone, by: missing)
                self.computer = Self.shift(self.computer, by: missing)
            }
        }
        self.microphone.removeFirst()
        self.microphone.append(Self.normalized(microphone))
        self.computer.removeFirst()
        self.computer.append(Self.normalized(computer))
        updatedAt = date
    }

    func levels(for source: Source, at date: Date = .now) -> [Float] {
        let levels = source == .microphone ? microphone : computer
        guard let updatedAt else { return levels }
        let missing = Int(min(Double(Self.capacity), max(0, (date.timeIntervalSince(updatedAt) - Self.staleTolerance) / Self.interval)))
        return Self.shift(levels, by: missing)
    }

    mutating func reset() { self = Self() }

    private static func normalized(_ level: Float) -> Float {
        level.isFinite ? min(1, max(0, level)) : 0
    }

    private static func shift(_ levels: [Float], by count: Int) -> [Float] {
        guard count > 0 else { return levels }
        return Array(levels.dropFirst(count)) + [Float](repeating: 0, count: min(count, capacity))
    }
}
