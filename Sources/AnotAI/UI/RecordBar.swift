import SwiftUI

struct RecordBar: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                recordingStatus
                audioMeters
                Spacer(minLength: 8)
                processingStatus
                captureButtons
            }

            VStack(spacing: 10) {
                HStack {
                    recordingStatus
                    Spacer()
                    captureButtons
                }
                HStack {
                    audioMeters
                    Spacer(minLength: 8)
                    processingStatus
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(CoastalTheme.surface)
    }

    private var recordingStatus: some View {
        let statusColor = recorder.isPaused ? CoastalTheme.secondaryText : CoastalTheme.danger

        return HStack(spacing: 7) {
            Image(systemName: recorder.isPaused ? "pause.fill" : "circle.fill")
                .anotaiFont(size: 9)
                .foregroundStyle(statusColor)
            Text(recorder.isPaused ? "Em pausa" : "Gravando")
                .anotaiFont(size: 12.5, weight: .semibold)
                .foregroundStyle(statusColor)

            Group {
                if case .recording(_, let started) = recorder.state {
                    TimelineView(.periodic(from: started, by: 1.0)) { context in
                        Text(formatClock(recorder.elapsedRecordingTime(at: context.date)))
                    }
                } else {
                    Text(formatClock(recorder.elapsedRecordingTime()))
                }
            }
            .anotaiFont(size: 12.5, weight: .medium, monospacedDigit: true)
            .foregroundStyle(CoastalTheme.text)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(recorder.isPaused ? CoastalTheme.surfaceRaised : CoastalTheme.dangerSoft, in: Capsule())
        .fixedSize()
    }

    private var audioMeters: some View {
        HStack(spacing: 14) {
            AudioSourceMeter(source: .microphone, history: recorder.audioLevelHistory,
                             isActive: recorder.isRecording && !recorder.isPaused)
            AudioSourceMeter(source: .computer, history: recorder.audioLevelHistory,
                             isActive: recorder.isRecording && !recorder.isPaused, isAvailable: recorder.captureSystemAudio)
        }
        .fixedSize()
    }

    @ViewBuilder private var processingStatus: some View {
        if recorder.pendingChunks > 0 {
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("Transcrevendo (\(recorder.pendingChunks))")
                    .anotaiTextStyle(.caption)
                    .foregroundStyle(CoastalTheme.secondaryText)
            }
            .fixedSize()
        }
    }

    private var captureButtons: some View {
        HStack(spacing: 12) {
            Button {
                Task { await recorder.togglePause() }
            } label: {
                Label(recorder.isPaused ? "Retomar" : "Pausar", systemImage: recorder.isPaused ? "play.fill" : "pause.fill")
                    .anotaiFont(size: 12.5, weight: .semibold)
            }
            .buttonStyle(.anotaiStandard)
            .disabled(recorder.isChangingCapture)

            Button {
                Task { await recorder.stop() }
            } label: {
                Label("Parar", systemImage: "stop.fill")
                    .anotaiFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(CoastalTheme.dangerAction, in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.anotaiPlain)
            .keyboardShortcut(".", modifiers: .command)
            .disabled(recorder.isChangingCapture)
        }
        .fixedSize()
    }
}
