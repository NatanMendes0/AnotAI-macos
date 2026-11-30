import Foundation

/// Speech checks for the mono PCM16 WAVs produced by the recorder. Unknown
/// formats are left to the STT engine instead of being mistaken for silence.
struct TranscriptionAudio {
    private let samples: [Int16]
    private let sampleRate: Int

    init?(wavData: Data) {
        guard wavData.count >= 12,
              String(data: wavData[0..<4], encoding: .ascii) == "RIFF",
              String(data: wavData[8..<12], encoding: .ascii) == "WAVE" else { return nil }

        func uint16(at offset: Int) -> UInt16 {
            wavData.withUnsafeBytes { UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self)) }
        }
        func uint32(at offset: Int) -> UInt32 {
            wavData.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self)) }
        }

        var rate: Int?
        var payload: Range<Int>?
        var offset = 12
        while offset <= wavData.count - 8 {
            let size = Int(uint32(at: offset + 4))
            let start = offset + 8
            guard size <= wavData.count - start else { return nil }
            let name = String(data: wavData[offset..<(offset + 4)], encoding: .ascii)
            if name == "fmt " {
                guard size >= 16, uint16(at: start) == 1,
                      uint16(at: start + 2) == 1, uint16(at: start + 14) == 16 else { return nil }
                rate = Int(uint32(at: start + 4))
            } else if name == "data" {
                payload = start..<(start + size)
            }
            offset = start + size + size % 2
        }
        guard let rate, rate > 0, let payload, payload.count.isMultiple(of: 2) else { return nil }
        self.sampleRate = rate
        self.samples = wavData.subdata(in: payload).withUnsafeBytes {
            $0.bindMemory(to: Int16.self).map { Int16(littleEndian: $0) }
        }
    }

    var hasSpeech: Bool { AudioMath.hasSpeech(samples, sampleRate: sampleRate) }

    /// Keep real short phrases, including “E aí”, when the audio supports them.
    /// Padding accommodates minor timestamp differences between STT engines.
    func filter(_ segments: [WhisperSegment]) -> [WhisperSegment] {
        let duration = Double(samples.count) / Double(sampleRate)
        return segments.filter { segment in
            guard segment.start.isFinite, segment.end.isFinite, segment.end > segment.start else { return false }
            let start = Int(max(0, min(duration, segment.start - 0.2)) * Double(sampleRate))
            let end = Int(max(0, min(duration, segment.end + 0.2)) * Double(sampleRate))
            guard start < end else { return false }
            return AudioMath.hasSpeech(samples[start..<end], sampleRate: sampleRate)
        }
    }
}
