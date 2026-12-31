import AVFoundation

/// Plays both channels of a saved meeting together.
@MainActor
final class Player: ObservableObject {
    @Published private(set) var playing = false
    @Published private(set) var time = 0.0
    private var players: [AVAudioPlayer] = []
    private var files: [URL] = []
    private var timer: Timer?

    func toggle(_ f: [URL]) { playing ? pause() : play(f, from: files == f ? time : 0) }

    func play(_ f: [URL], from: Double) {
        if files != f { stop(); players = f.compactMap { try? AVAudioPlayer(contentsOf: $0) }; files = f }
        guard let longest = players.map(\.duration).max() else { return }
        let at = from >= longest - 0.2 ? 0 : max(0, from)
        players.forEach { $0.pause(); $0.currentTime = min(at, $0.duration) }
        guard let now = players.first?.deviceCurrentTime else { return }
        players.forEach { $0.prepareToPlay(); $0.play(atTime: now + 0.05) }
        time = at; playing = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
    }

    private func tick() {
        guard let p = players.filter(\.isPlaying).max(by: { $0.currentTime < $1.currentTime }) else {
            if time > 0 { pause(); time = 0 }
            return
        }
        time = p.currentTime
    }

    func pause() { players.forEach { $0.pause() }; timer?.invalidate(); timer = nil; playing = false }
    func stop() { pause(); players = []; files = []; time = 0 }
}
