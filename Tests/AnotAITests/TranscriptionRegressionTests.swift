import Foundation
import Testing
@testable import AnotAI

@Suite struct TranscriptionRegressionTests {
    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("anotai-stt-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func clickSamples() -> [Int16] {
        var samples = [Int16](repeating: 0, count: 16000 * 10)
        for second in stride(from: 1, to: 10, by: 2) {
            for index in (16000 * second)..<(16000 * second + 640) {
                samples[index] = 8000 // 40 ms transient, loud enough to pass the old RMS gate
            }
        }
        return samples
    }

    @Test func clicksDoNotCountAsSpeechButShortUtterancesDo() {
        let clicks = clickSamples()
        #expect(AudioMath.rms(clicks) > 120)
        #expect(!AudioMath.hasSpeech(clicks))
        #expect(!AudioMath.hasSpeech([Int16](repeating: 1000, count: 3520))) // 220 ms noise
        let shortUtterance = [Int16](repeating: 0, count: 3200)
            + [Int16](repeating: 500, count: 6400)
            + [Int16](repeating: 0, count: 3200)
        #expect(AudioMath.hasSpeech(shortUtterance)) // under one second, including at stop
        #expect(!AudioMath.hasSpeech([Int16](repeating: 80, count: 16000 * 10)))
    }

    @Test func stopFlushesShortSpeechAndSkipsSilentStream() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = try RecordingSession(meetingID: UUID(), folder: folder, chunkSeconds: 20, captureSystem: true)
        let captureID = UUID()
        var jobs: [TranscriptionJob] = []
        session.onChunk = { jobs.append($0) }
        defer {
            for job in jobs {
                if let mic = job.micURL { try? FileManager.default.removeItem(at: mic) }
            }
        }
        session.acceptSamples(from: captureID)
        session.appendMic([Int16](repeating: 500, count: 12800), captureID: captureID)
        session.appendSystem([Int16](repeating: 0, count: 12800), captureID: captureID)
        #expect(session.finish() == 0.8)
        #expect(jobs.count == 1)
        #expect(jobs.first?.micURL != nil)
        #expect(jobs.first?.sysURL == nil)
    }

    @Test func silenceWithClicksIsSavedWithoutEnqueuingSTT() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = try RecordingSession(meetingID: UUID(), folder: folder, chunkSeconds: 20, captureSystem: false)
        let captureID = UUID()
        var count = 0
        session.onChunk = { _ in count += 1 }
        session.acceptSamples(from: captureID)
        session.appendMic(clickSamples(), captureID: captureID)
        #expect(session.finish() == 10)
        #expect(count == 0)
        #expect(try Data(contentsOf: session.micFileURL).count == 44 + 16000 * 10 * 2)
    }

    @Test func audioEvidenceFiltersSilentSegmentsWithoutBlockingRealGreeting() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("audio.wav")
        var samples = clickSamples()
        for index in 0..<16000 { samples[index] = 500 }
        try WavWriter.write(samples: samples, to: wav)
        let activity = try #require(TranscriptionAudio(wavData: Data(contentsOf: wav)))
        let greeting = WhisperSegment(start: 0, end: 1, text: "E aí?")
        let phantom = WhisperSegment(start: 2, end: 9, text: "E aí")
        #expect(activity.filter([greeting, phantom]) == [greeting])
    }

    @Test func silentWAVDoesNotLaunchWhisperOrCallCloud() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("silence.wav")
        try WavWriter.write(samples: clickSamples(), to: wav)
        let local = WhisperTranscriber(binary: folder.appendingPathComponent("not-installed"),
                                       model: folder.appendingPathComponent("not-installed.bin"), language: "pt")
        #expect(try await local.transcribe(wav: wav).isEmpty)
        // An empty key list ensures a regression fails without making an HTTP request.
        let cloud = CloudTranscriber(engine: .groq, keys: [], model: "whisper-large-v3-turbo", language: "pt")
        #expect(try await cloud.transcribe(wav: wav).isEmpty)
    }

    @Test func missingLocalModelReportsLiveErrorAndCompletesJob() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("audio.wav")
        try WavWriter.write(samples: [Int16](repeating: 500, count: 16000), to: wav)
        let errors = Atomic<[String]>([])
        let segments = Atomic<[TranscriptSegment]>([])
        let configuration = TranscriptionPipeline.Configuration(
            engine: .local, keys: ["unused-cloud-key"], cloudFallback: true,
            localTranscriber: .failure(WhisperError.modelNotFound)
        )
        let pipeline = TranscriptionPipeline(configuration: { configuration },
            onSegments: { _, value, _ in segments.value = value }, onPending: { _ in },
            onError: { errors.value.append($0) })
        var job = TranscriptionJob(meetingID: UUID(), micURL: wav)
        job.keepFiles = true
        let queuedJob = job
        await withCheckedContinuation { continuation in
            Task { await pipeline.enqueue(queuedJob) { continuation.resume() } }
        }
        #expect(errors.value == [WhisperError.modelNotFound.localizedDescription])
        #expect(segments.value.isEmpty)
        #expect(FileManager.default.fileExists(atPath: wav.path))
    }

    @Test func localModeUsesLocalBinaryEvenWithCloudKeysAndFallbackEnabled() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("audio.wav")
        try WavWriter.write(samples: [Int16](repeating: 500, count: 16000), to: wav)
        let binary = folder.appendingPathComponent("whisper-cli")
        let script = #"""
        #!/bin/sh
        set -eu
        while [ "$#" -gt 0 ]; do
            if [ "$1" = "-of" ]; then
                shift
                output="$1"
            fi
            shift
        done
        printf '%s' '{"transcription":[{"offsets":{"from":0,"to":1000},"text":"E aí?"}]}' > "$output.json"
        """#
        try script.write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
        let local = WhisperTranscriber(binary: binary, model: folder.appendingPathComponent("model.bin"), language: "pt")
        let configuration = TranscriptionPipeline.Configuration(
            engine: .local, keys: ["unused-cloud-key"], cloudFallback: true, localTranscriber: .success(local)
        )
        let segments = Atomic<[TranscriptSegment]>([])
        let errors = Atomic<[String]>([])
        let pipeline = TranscriptionPipeline(configuration: { configuration },
            onSegments: { _, value, _ in segments.value = value }, onPending: { _ in },
            onError: { errors.value.append($0) })
        let job = TranscriptionJob(meetingID: UUID(), micURL: wav, micStart: 20)
        await withCheckedContinuation { continuation in
            Task { await pipeline.enqueue(job) { continuation.resume() } }
        }
        #expect(errors.value.isEmpty)
        #expect(segments.value.map(\.text) == ["E aí?"])
        #expect(segments.value.first?.start == 20)
    }
}
