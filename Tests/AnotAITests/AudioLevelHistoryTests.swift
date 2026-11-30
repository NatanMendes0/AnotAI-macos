import Foundation
import Testing
@testable import AnotAI

@Suite struct AudioLevelHistoryTests {
    private let origin = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func keepsBothSourcesIndependentAndBoundsTheHistory() {
        var history = AudioLevelHistory()
        for index in 0..<100 {
            history.append(microphone: index.isMultiple(of: 2) ? 0.25 : 0.5, computer: 0.75,
                           at: origin.addingTimeInterval(Double(index) * 0.1))
        }
        #expect(history.microphone.count == AudioLevelHistory.capacity)
        #expect(history.computer.count == AudioLevelHistory.capacity)
        #expect(Array(history.microphone.suffix(2)) == [0.25, 0.5])
        #expect(history.computer.allSatisfy { $0 == 0.75 })
    }

    @Test func repeatedLevelsStillAdvanceTheWaveform() {
        var history = AudioLevelHistory()
        for index in 0..<4 {
            history.append(microphone: 0.4, computer: 0, at: origin.addingTimeInterval(Double(index) * 0.1))
        }
        #expect(Array(history.microphone.suffix(4)) == [0.4, 0.4, 0.4, 0.4])
        #expect(history.microphone.dropLast(4).allSatisfy { $0 == 0 })
        #expect(history.computer.allSatisfy { $0 == 0 })
    }

    @Test func clampsLevelsAndRejectsInvalidSamples() {
        var history = AudioLevelHistory()
        history.append(microphone: -1, computer: 2, at: origin)
        history.append(microphone: .nan, computer: .infinity, at: origin.addingTimeInterval(0.1))
        #expect(Array(history.microphone.suffix(2)) == [0, 0])
        #expect(Array(history.computer.suffix(2)) == [1, 0])
        #expect(history.microphone.allSatisfy { $0.isFinite })
        #expect(history.computer.allSatisfy { $0.isFinite })
    }

    @Test func missingCallbacksAgeIntoSilenceWithoutMutatingHistory() {
        var history = AudioLevelHistory()
        history.append(microphone: 1, computer: 0.5, at: origin)
        #expect(history.levels(for: .microphone, at: origin.addingTimeInterval(0.2)).last == 1)
        #expect(history.levels(for: .microphone, at: origin.addingTimeInterval(0.5)).last == 0)
        #expect(history.levels(for: .computer, at: origin.addingTimeInterval(4)).allSatisfy { $0 == 0 })
        #expect(history.microphone.last == 1)
        #expect(history.updatedAt == origin)
    }

    @Test func longGapsDoNotBringOldActivityBack() {
        var history = AudioLevelHistory()
        history.append(microphone: 1, computer: 1, at: origin)
        history.append(microphone: 0.25, computer: 0, at: origin.addingTimeInterval(10))
        #expect(history.microphone.dropLast().allSatisfy { $0 == 0 })
        #expect(history.microphone.last == 0.25)
        #expect(history.computer.allSatisfy { $0 == 0 })
    }

    @Test func ignoresOutOfOrderCallbacksAndResetClearsBothSources() {
        var history = AudioLevelHistory()
        history.append(microphone: 0.5, computer: 0.75, at: origin)
        let current = history
        history.append(microphone: 1, computer: 1, at: origin.addingTimeInterval(-1))
        #expect(history == current)
        history.reset()
        #expect(history == AudioLevelHistory())
    }

    @Test(arguments: [true, false])
    func capturePublishesEachSourceAndExpiresTheOther(microphoneFirst: Bool) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("anotai-levels-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = try RecordingSession(meetingID: UUID(), folder: folder, chunkSeconds: 20, captureSystem: true)
        var published: [(Float, Float)] = []
        session.onLevels = { published.append(($0, $1)) }
        let captureID = UUID()
        session.acceptSamples(from: captureID)
        let quiet = [Int16](repeating: 3000, count: 160)
        let loud = [Int16](repeating: 6000, count: 160)
        if microphoneFirst { session.appendMic(quiet, captureID: captureID) }
        else { session.appendSystem(quiet, captureID: captureID) }
        session.acceptSamples(from: captureID) // Drain the first sample before waiting.
        try await Task.sleep(nanoseconds: 350_000_000)
        if microphoneFirst { session.appendSystem(loud, captureID: captureID) }
        else { session.appendMic(loud, captureID: captureID) }
        _ = session.finish() // Drain callbacks and close the WAV files.

        #expect(published.count == 2)
        let first = try #require(published.first)
        let last = try #require(published.last)
        #expect(first.0 == (microphoneFirst ? 0.5 : 0))
        #expect(first.1 == (microphoneFirst ? 0 : 0.5))
        #expect(last.0 == (microphoneFirst ? 0 : 1))
        #expect(last.1 == (microphoneFirst ? 1 : 0))
    }
}
