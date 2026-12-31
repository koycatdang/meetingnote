import Accelerate
import Foundation

/// Removes what the speakers play from the microphone, given what the Mac sent to them. A partitioned frequency-domain
/// adaptive filter: a background copy learns all the time, and the foreground one, which makes the output, takes over
/// its weights only when they do better, so the user's own voice does not spoil them.
final class EchoFilter {
    static let block = 256                                  // 16 ms at 16 kHz
    private let n = 512, parts = 20                         // 320 ms of echo tail
    private let fft = vDSP_create_fftsetup(9, FFTRadix(kFFTRadix2))!
    private struct Spectrum { var re = [Float](repeating: 0, count: 512), im = [Float](repeating: 0, count: 512) }
    private var x = [Float](repeating: 0, count: 512)
    private var history: [Spectrum], fg: [Spectrum], bg: [Spectrum]
    private var head = 0
    private var ed: Float = 0, ef: Float = 0, eb: Float = 0, ey: Float = 0, er: Float = 0
    private var gain: Float = 1

    init() {
        history = Array(repeating: Spectrum(), count: parts); fg = history; bg = history
    }
    deinit { vDSP_destroy_fftsetup(fft) }

    private func transform(_ s: inout Spectrum, _ dir: FFTDirection) {
        s.re.withUnsafeMutableBufferPointer { r in s.im.withUnsafeMutableBufferPointer { i in
            var z = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
            vDSP_fft_zip(fft, &z, 1, 9, dir)
        } }
        if dir == FFTDirection(FFT_INVERSE) { s.re = vDSP.divide(s.re, 512); s.im = vDSP.divide(s.im, 512) }
    }

    private func estimate(_ w: [Spectrum]) -> [Float] {
        var y = Spectrum()
        for p in 0..<parts {
            let h = history[(head + p) % parts]
            for k in 0..<n {
                y.re[k] += w[p].re[k] * h.re[k] - w[p].im[k] * h.im[k]
                y.im[k] += w[p].re[k] * h.im[k] + w[p].im[k] * h.re[k]
            }
        }
        transform(&y, FFTDirection(FFT_INVERSE))
        return Array(y.re[256...])
    }

    /// One block of microphone and the block the speakers were given at the same time.
    func process(_ mic: [Float], _ ref: [Float]) -> [Float] {
        x = Array(x[256...]) + ref
        var s = Spectrum(); s.re = x
        transform(&s, FFTDirection(FFT_FORWARD))
        head = (head + parts - 1) % parts
        history[head] = s

        let yf = estimate(fg), yb = estimate(bg)
        let e = vDSP.subtract(mic, yf), b = vDSP.subtract(mic, yb)
        func smooth(_ v: inout Float, _ a: [Float]) { v = 0.9 * v + 0.1 * vDSP.sumOfSquares(a) }
        smooth(&ed, mic); smooth(&ef, e); smooth(&eb, b); smooth(&ey, yf); smooth(&er, ref)

        if er > 1e-5 {
            var err = Spectrum(); err.re = [Float](repeating: 0, count: 256) + b
            transform(&err, FFTDirection(FFT_FORWARD))
            var power = [Float](repeating: 1e-2, count: n)
            for h in history { for k in 0..<n { power[k] += h.re[k] * h.re[k] + h.im[k] * h.im[k] } }
            for p in 0..<parts {
                let h = history[(head + p) % parts]
                var g = Spectrum()
                for k in 0..<n {
                    let m = 0.4 / power[k]
                    g.re[k] = m * (h.re[k] * err.re[k] + h.im[k] * err.im[k])
                    g.im[k] = m * (h.re[k] * err.im[k] - h.im[k] * err.re[k])
                }
                transform(&g, FFTDirection(FFT_INVERSE))
                for k in 0..<256 { g.im[k] = 0; g.re[k + 256] = 0; g.im[k + 256] = 0 }
                transform(&g, FFTDirection(FFT_FORWARD))
                vDSP.add(bg[p].re, g.re, result: &bg[p].re); vDSP.add(bg[p].im, g.im, result: &bg[p].im)
            }
            if eb < 0.8 * ef { fg = bg; ef = eb } else if eb > 4 * ed { bg = fg; eb = ef }
        }
        if ef > 1.5 * ed, ed > 1e-6 { fg = Array(repeating: Spectrum(), count: parts); ef = ed } // the room changed

        // what is left when only the speakers were heard is still faintly intelligible: turn it down
        let r = ey > 1e-6 ? ef / ey : 1
        let want = max(0, min(1, (r - 0.12) / 0.3))
        let from = gain; gain += (want - gain) * (want > gain ? 0.6 : 0.25)
        return e.enumerated().map { $0.element * (from + (gain - from) * Float($0.offset) / 256) }
    }
}

/// Lines up the two captures by their time stamps and feeds them to the filter.
final class EchoCanceller {
    private let filter = EchoFilter()
    private let queue = DispatchQueue(label: "echo", qos: .userInitiated)
    private static let lead = 512                       // the filter sees the speakers 32 ms early, for clock error
    private struct Stream { var pcm: [Float] = []; var start = 0; var end: Int { start + pcm.count } }
    private var mic = Stream(), ref = Stream()
    private let t0: Double
    private let out: ([Float], Double) -> Void

    init(t0: Double, out: @escaping ([Float], Double) -> Void) { self.t0 = t0; self.out = out }

    /// Puts `pcm`, captured at `time` (seconds of system uptime), where it belongs. The two devices' clocks drift apart:
    /// more than 20 ms off is put right by a gap or a cut.
    private func add(_ pcm: [Float], _ time: Double, _ s: inout Stream) {
        let at = Int((time - t0) * 16000)
        if s.pcm.isEmpty, s.end == 0 || abs(at - s.end) > 320 { s.start = max(s.end, at) }
        let off = at - s.end
        var p = pcm[...]
        if off > 320 { s.pcm += [Float](repeating: 0, count: min(off, 16000 * 5)) } else if off < -320 { p = p.dropFirst(-off) }
        s.pcm += p
    }

    func speakers(_ pcm: [Float], _ time: Double) { queue.async { [self] in add(pcm, time, &ref); run() } }
    func microphone(_ pcm: [Float], _ time: Double) { queue.async { [self] in add(pcm, time, &mic); run() } }
    func flush() { queue.sync { run(force: true) } }

    private func run(force: Bool = false) {
        let b = EchoFilter.block
        var clean: [Float] = [], used = 0
        while mic.pcm.count - used >= b {
            let at = mic.start + used, need = at + Self.lead + b
            // wait for the speakers' side, but not for ever: it may have stopped
            if ref.end < need, !force, mic.end - at < 6400 { break }
            let r = (at + Self.lead..<need).map { i in i >= ref.start && i < ref.end ? ref.pcm[i - ref.start] : 0 }
            clean += filter.process(Array(mic.pcm[used..<used + b]), r)
            used += b
        }
        let from = t0 + Double(mic.start) / 16000
        mic.pcm.removeFirst(used); mic.start += used
        let old = min(ref.pcm.count, max(0, mic.start - ref.start))
        ref.pcm.removeFirst(old); ref.start += old
        if !clean.isEmpty { out(clean, from) }
    }
}

/// The last resort against echo: a microphone line that says what the others were saying at that very moment.
func isEcho(_ mic: Line, of others: [Line]) -> Bool {
    func words(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    let near = others.filter { $0.start - 1 < mic.end && $0.end + 1 > mic.start }
    guard let a = near.map(\.start).min(), let b = near.map(\.end).max(), mic.start > a - 1, mic.end < b + 1.5 else { return false }
    let w = words(mic.text), o = near.sorted { $0.start < $1.start }.flatMap { words($0.text) }
    guard w.count >= 3, o.count >= 2 else { return false }
    let pairs = Set(zip(o, o.dropFirst()).map { $0 + " " + $1 })
    let hit = zip(w, w.dropFirst()).filter { pairs.contains($0 + " " + $1) }.count
    return Double(hit) >= 0.5 * Double(w.count - 1)
}
