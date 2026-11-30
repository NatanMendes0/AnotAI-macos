import Foundation

/// Serial background worker that turns audio chunks into transcript segments.
/// Chunks arrive during recording (every ~20 s per stream) and drain FIFO;
/// full-file retranscription jobs go through the same path.
actor TranscriptionPipeline {
    struct Configuration: Sendable {
        var engine: STTEngine = .local
        var keys: [String] = []
        var model = ""
        var language = "pt"
        var cloudFallback = false
        var localTranscriber: Result<WhisperTranscriber, Error> = .failure(WhisperError.modelNotFound)

        @MainActor
        static func snapshot(settings: AppSettings) -> Configuration {
            var configuration = Configuration(
                engine: settings.sttEngine,
                keys: settings.resolvedSTTKeys(),
                model: settings.resolvedSTTModel(),
                language: settings.language,
                cloudFallback: settings.sttCloudFallback
            )
            if configuration.engine == .local || configuration.cloudFallback {
                configuration.localTranscriber = Result { try WhisperTranscriber(settings: settings) }
            }
            return configuration
        }
    }

    private let configuration: @MainActor @Sendable () -> Configuration
    private var queue: [(job: TranscriptionJob, completed: @Sendable () -> Void)] = []
    private var draining = false
    /// Tail text of the previous chunk per (meeting, speaker) — used as a Whisper prompt.
    private var context: [String: String] = [:]

    private let onSegments: @MainActor @Sendable (UUID, [TranscriptSegment], _ replace: Bool) -> Void
    private let onPending: @Sendable (Int) -> Void
    private let onError: @Sendable (String) -> Void

    init(
        settings: AppSettings,
        onSegments: @escaping @MainActor @Sendable (UUID, [TranscriptSegment], _ replace: Bool) -> Void,
        onPending: @escaping @Sendable (Int) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) {
        self.init(configuration: { Configuration.snapshot(settings: settings) },
                  onSegments: onSegments, onPending: onPending, onError: onError)
    }

    init(
        configuration: @escaping @MainActor @Sendable () -> Configuration,
        onSegments: @escaping @MainActor @Sendable (UUID, [TranscriptSegment], _ replace: Bool) -> Void,
        onPending: @escaping @Sendable (Int) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) {
        self.configuration = configuration
        self.onSegments = onSegments
        self.onPending = onPending
        self.onError = onError
    }

    var pendingCount: Int { queue.count + (draining ? 1 : 0) }

    func enqueue(_ job: TranscriptionJob, completed: @escaping @Sendable () -> Void = {}) {
        queue.append((job, completed))
        onPending(pendingCount)
        if !draining {
            draining = true
            Task { await drain() }
        }
    }

    private func drain() async {
        while !queue.isEmpty {
            let entry = queue.removeFirst()
            onPending(pendingCount)
            await process(entry.job)
            entry.completed()
            onPending(pendingCount)
        }
        draining = false
        onPending(0)
    }

    private func process(_ job: TranscriptionJob) async {
        defer {
            if !job.keepFiles {
                for url in [job.micURL, job.sysURL].compactMap({ $0 }) {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }

        let snap = await configuration()

        var localTranscriber: WhisperTranscriber?
        var localInitError: Error?
        if snap.engine == .local || snap.cloudFallback {
            do {
                localTranscriber = try snap.localTranscriber.get()
            } catch {
                localInitError = error
            }
        }

        if snap.engine == .local, localTranscriber == nil {
            // Recordings still save their full audio, but missing local setup
            // must also be reported for live chunks, not only retranscription.
            onError(localInitError?.localizedDescription ?? WhisperError.binaryNotFound.localizedDescription)
            return
        }

        var segments: [TranscriptSegment] = []

        func run(_ url: URL, start: Double, speaker: Speaker) async {
            let contextKey = "\(job.meetingID.uuidString)-\(speaker.rawValue)"
            do {
                let raw: [WhisperSegment]
                if snap.engine != .local {
                    let cloud = CloudTranscriber(
                        engine: snap.engine,
                        keys: snap.keys,
                        model: snap.model,
                        language: snap.language
                    )
                    do {
                        raw = try await cloud.transcribe(
                            wav: url,
                            prompt: job.replaceTranscript ? nil : context[contextKey],
                            timeout: max(180, job.timeout)
                        )
                    } catch {
                        if snap.cloudFallback, let local = localTranscriber {
                            onError("Aviso (\(snap.engine.shortLabel)): \(error.localizedDescription) — usando Whisper local como reserva.")
                            raw = try await local.transcribe(
                                wav: url,
                                prompt: job.replaceTranscript ? nil : context[contextKey],
                                timeout: job.timeout
                            )
                        } else {
                            throw error
                        }
                    }
                } else if let local = localTranscriber {
                    raw = try await local.transcribe(
                        wav: url,
                        prompt: job.replaceTranscript ? nil : context[contextKey],
                        timeout: job.timeout
                    )
                } else {
                    throw localInitError ?? WhisperError.binaryNotFound
                }

                for seg in raw {
                    segments.append(TranscriptSegment(
                        speaker: speaker,
                        start: start + seg.start,
                        end: start + seg.end,
                        text: seg.text
                    ))
                }
                if let lastText = raw.last?.text {
                    context[contextKey] = lastText
                }
            } catch {
                onError(error.localizedDescription)
            }
        }

        if let mic = job.micURL { await run(mic, start: job.micStart, speaker: .me) }
        if let sys = job.sysURL { await run(sys, start: job.sysStart, speaker: .them) }

        if !segments.isEmpty || job.replaceTranscript {
            await onSegments(job.meetingID, segments.sorted { $0.start < $1.start }, job.replaceTranscript)
        }
    }

    /// Re-runs Whisper over the full-session WAVs in a meeting's folder.
    /// Useful after changing models, or to recover a meeting whose live
    /// transcription was interrupted.
    func retranscribe(meetingID: UUID, folder: URL, completed: @escaping @Sendable () -> Void = {}) {
        var job = TranscriptionJob(meetingID: meetingID)
        let mic = folder.appendingPathComponent("mic.wav")
        let sys = folder.appendingPathComponent("system.wav")
        if FileManager.default.fileExists(atPath: mic.path) { job.micURL = mic }
        if FileManager.default.fileExists(atPath: sys.path) { job.sysURL = sys }
        guard job.micURL != nil || job.sysURL != nil else {
            onError("Nenhum arquivo de áudio foi encontrado para esta reunião.")
            completed()
            return
        }
        job.keepFiles = true
        job.replaceTranscript = true
        job.timeout = 3600
        enqueue(job, completed: completed)
    }
}
