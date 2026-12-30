import AppKit

// Short, non-musical interface sounds. Generate mono PCM locally, with a
// rounded attack and a smooth tail to avoid abrupt speaker clicks.
enum Cue: CaseIterable {
    case start, finish, discard

    var audio: Data {
        let sweep: (Double, Double, Double)
        switch self {
        case .start: sweep = (410, 1070, 0.115)
        case .finish: sweep = (895, 480, 0.140)
        case .discard: sweep = (345, 135, 0.095)
        }
        let (low, high, duration) = sweep
        let rate = 44100
        let count = Int(Double(rate) * duration)
        var data = Data()
        func write<T:FixedWidthInteger>(_ n:T) {
            var value = n.littleEndian
            withUnsafeBytes(of:&value) { data.append(contentsOf:$0) }
        }
        data.append(contentsOf:"RIFF".utf8)
        write(UInt32(36 + count*2))
        data.append(contentsOf:"WAVEfmt ".utf8)
        write(UInt32(16)); write(UInt16(1)); write(UInt16(1))
        write(UInt32(rate)); write(UInt32(rate*2)); write(UInt16(2)); write(UInt16(16))
        data.append(contentsOf:"data".utf8)
        write(UInt32(count*2))
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let x = t / duration
            let phase = 2 * Double.pi * (high*t + (low-high)*duration*(1-exp(-5*x))/5)
            let envelope = (1-exp(-800*t)) * exp(-4*x) * (1-x*x)
            let sample = sin(phase) + 0.13*sin(2.02*phase)*exp(-35*t)
            write(Int16(19000 * sample * envelope))
        }
        return data
    }
}

@MainActor final class Feedback {
    private let sounds = Cue.allCases.compactMap { cue in NSSound(data:cue.audio).map { (cue,$0) } }
    var enabled: Bool { UserDefaults.standard.object(forKey:"cueEnabled") as? Bool ?? true }
    func play(_ cue:Cue) {
        guard enabled, let sound = sounds.first(where:{ $0.0 == cue })?.1 else { return }
        for (_,s) in sounds where s.isPlaying { s.stop() }
        sound.volume = Float(UserDefaults.standard.object(forKey:"cueVolume") as? Double ?? 0.40)
        sound.currentTime = 0
        sound.play()
    }
}
