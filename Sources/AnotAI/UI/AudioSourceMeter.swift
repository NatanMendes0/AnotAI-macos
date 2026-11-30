import SwiftUI

/// Fixed-position responsive audio meter bars for one real capture source.
/// Bars stay anchored in place and grow/shrink vertically from the center
/// according to live audio energy (iOS / classic equalizer style).
struct AudioSourceMeter: View {
    let source: AudioLevelHistory.Source
    let history: AudioLevelHistory
    let isActive: Bool
    var isAvailable = true
    var compact = false

    private var title: String { source == .microphone ? "Microfone" : "Computador" }
    private var icon: String { source == .microphone ? "mic.fill" : "speaker.wave.2.fill" }
    private var barCount: Int { compact ? 9 : 16 }

    var body: some View {
        TimelineView(.animation(minimumInterval: AudioLevelHistory.interval, paused: !isActive || !isAvailable)) { context in
            let historyLevels = isActive && isAvailable
                ? history.levels(for: source, at: context.date)
                : [Float](repeating: 0, count: AudioLevelHistory.capacity)
            let barLevels = Self.equalizerBarLevels(from: historyLevels, barCount: barCount)

            Group {
                if compact {
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .anotaiFont(size: 8, weight: .medium)
                            .frame(width: 10)
                        FixedEqualizerBars(barLevels: barLevels, compact: true)
                            .frame(width: 56, height: 12)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(title, systemImage: icon)
                            .anotaiFont(size: 10.5, weight: .medium)
                            .foregroundStyle(CoastalTheme.secondaryText)
                        FixedEqualizerBars(barLevels: barLevels, compact: false)
                            .frame(width: 96, height: 22)
                    }
                }
            }
            .foregroundStyle(CoastalTheme.accent)
            .opacity(isAvailable ? 1 : 0.4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Nível do áudio do \(title.lowercased())")
            .accessibilityValue(!isAvailable ? "Desativado" : !isActive ? "Em pausa" : "\(Int((historyLevels.last ?? 0) * 100))%")
            .help(isAvailable ? "Áudio do \(title.lowercased())" : "Áudio do \(title.lowercased()) desativado para esta gravação")
        }
    }

    /// Computes fixed-position bar levels (`0...1`) driven by the latest instantaneous audio energy
    /// without scrolling bars across time.
    static func equalizerBarLevels(from historyLevels: [Float], barCount: Int) -> [Float] {
        guard barCount > 0 else { return [] }
        let current = clamp01(historyLevels.last ?? 0)
        guard current > 0.002 else {
            return [Float](repeating: 0, count: barCount)
        }

        let prev1 = clamp01(historyLevels.dropLast().last ?? current)
        let prev2 = clamp01(historyLevels.dropLast(2).last ?? prev1)
        let energy = Double(current)
        let boosted = sqrt(energy)
        let flux = Double(abs(current - prev1)) * 0.65 + Double(abs(prev1 - prev2)) * 0.35

        let mid = Double(barCount - 1) / 2.0
        return (0..<barCount).map { index in
            let normDist = mid > 0 ? abs(Double(index) - mid) / mid : 0
            // Center-weighted profile matching iOS / classic equalizer meters.
            let bell = 1.0 - 0.45 * (normDist * normDist)
            let phase = energy * 14.0 + flux * 19.0
            let bandWave = 0.72 + 0.28 * sin(Double(index) * 1.45 + phase)
            let scaled = boosted * bell * bandWave
            return Float(min(1.0, max(0.08, scaled)))
        }
    }

    private static func clamp01(_ value: Float) -> Float {
        value.isFinite ? min(1, max(0, value)) : 0
    }
}

private struct FixedEqualizerBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let barLevels: [Float]
    let compact: Bool

    var body: some View {
        GeometryReader { geometry in
            let width: CGFloat = compact ? 2.5 : 3
            let spacing = max(1, (geometry.size.width - width * CGFloat(barLevels.count)) / CGFloat(max(1, barLevels.count - 1)))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(barLevels.indices, id: \.self) { index in
                    let level = barLevels[index]
                    let minBarHeight: CGFloat = compact ? 2 : 3
                    let barHeight = max(minBarHeight, CGFloat(level) * geometry.size.height)
                    Capsule()
                        .fill(CoastalTheme.accent.opacity(level > 0.002 ? 0.95 : 0.28))
                        .frame(width: width, height: barHeight)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: barLevels)
        }
        .accessibilityHidden(true)
    }
}
