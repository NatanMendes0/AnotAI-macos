import SwiftUI

/// Centered blue waveform bars for one real capture source. The compact form
/// uses icons only; the meeting bar names each input explicitly.
struct AudioSourceMeter: View {
    let source: AudioLevelHistory.Source
    let history: AudioLevelHistory
    let isActive: Bool
    var isAvailable = true
    var compact = false

    private var title: String { source == .microphone ? "Microfone" : "Computador" }
    private var icon: String { source == .microphone ? "mic.fill" : "speaker.wave.2.fill" }

    var body: some View {
        TimelineView(.animation(minimumInterval: AudioLevelHistory.interval, paused: !isActive || !isAvailable)) { context in
            let levels = isActive && isAvailable
                ? history.levels(for: source, at: context.date)
                : [Float](repeating: 0, count: AudioLevelHistory.capacity)

            Group {
                if compact {
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.system(size: 8, weight: .medium))
                            .frame(width: 10)
                        waveform(Array(levels.suffix(14)))
                            .frame(width: 56, height: 10)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(title, systemImage: icon)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(CoastalTheme.secondaryText)
                        waveform(levels)
                            .frame(width: 96, height: 20)
                    }
                }
            }
            .foregroundStyle(CoastalTheme.accent)
            .opacity(isAvailable ? 1 : 0.4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Nível do áudio do \(title.lowercased())")
            .accessibilityValue(!isAvailable ? "Desativado" : !isActive ? "Em pausa" : "\(Int((levels.last ?? 0) * 100))%")
            .help(isAvailable ? "Áudio do \(title.lowercased())" : "Áudio do \(title.lowercased()) desativado para esta gravação")
        }
    }

    private func waveform(_ levels: [Float]) -> some View {
        AudioWaveformBars(levels: levels, compact: compact)
    }
}

private struct AudioWaveformBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let levels: [Float]
    let compact: Bool

    var body: some View {
        GeometryReader { geometry in
            let width: CGFloat = 2
            let spacing = max(0, (geometry.size.width - width * CGFloat(levels.count)) / CGFloat(max(1, levels.count - 1)))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(levels.indices, id: \.self) { index in
                    Capsule()
                        .fill(CoastalTheme.accent.opacity(levels[index] > 0.001 ? 0.95 : 0.3))
                        .frame(width: width, height: max(compact ? 1.5 : 2, CGFloat(levels[index].squareRoot()) * geometry.size.height))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .animation(reduceMotion ? nil : .linear(duration: AudioLevelHistory.interval), value: levels)
        }
        .accessibilityHidden(true)
    }
}
