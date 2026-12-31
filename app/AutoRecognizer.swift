import Foundation

/// Language detector shared by all channels (immutable once loaded).
enum LanguageID {
    private static let model: Result<OpaquePointer, Error> = Result {
        let bin = try Data(contentsOf: URL(fileURLWithPath: ModelStore.dir + "/tinylid.bin"))
        let vad = try Data(contentsOf: URL(fileURLWithPath: ModelStore.dir + "/silero_vad.onnx"))
        guard let m = bin.withUnsafeBytes({ tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, bin.count) }) else { throw AppError(L("Không nạp được tinylid")) }
        tinylid_set_threads(m, 4)
        _ = vad.withUnsafeBytes { tinylid_set_vad(m, $0.bindMemory(to: UInt8.self).baseAddress, vad.count) }
        return m
    }
    static func load() throws { _ = try model.get() }

    /// The likeliest of the app's languages and its share among them; nil without speech.
    static func detect(_ pcm: [Float]) -> (Lang, Float)? {
        guard let m = try? model.get() else { return nil }
        var speech = [Float](repeating: 0, count: pcm.count)
        let n = Int(tinylid_speech(m, pcm, pcm.count, &speech))
        guard n > 0 else { return nil }
        let langs = Int(tinylid_num_languages(m))
        var probs = [Float](repeating: 0, count: langs)
        // padded to 30 s as in training: the scores of short utterances are more reliable
        guard tinylid_predict_parallel(m, speech, n, 16000, 1, &probs) == 0 else { return nil }
        var best: (Lang, Float)?, sum: Float = 0
        for i in 0..<langs {
            guard let l = Lang(rawValue: String(cString: tinylid_language(m, UInt32(i)))), l != .auto else { continue }
            sum += probs[i]
            if probs[i] > best?.1 ?? -1 { best = (l, probs[i]) }
        }
        return best.map { ($0.0, sum > 0 ? $0.1 / sum : 0) }
    }
}

/// Cuts a channel into utterances at pauses, finds each one's language, and recognizes it with that language's pack.
final class AutoRecognizer: Listener {
    private static let chunk = 512                 // 32 ms
    private static let rate = 16000

    private let speaker: String, glossary: String, offset: Double
    private let onLine: (Line) -> Void, onPartial: (String, String) -> Void
    private let queue: DispatchQueue
    private var vad: OpaquePointer?
    private var rest: [Float] = []                 // audio not yet a whole VAD chunk
    private var utt: [Float] = []                  // the open utterance, or the lead-in before one
    private var uttStart = 0                       // its first sample on the channel's clock
    private var speaking = false
    private var speech = 0, silence = 0            // chunks
    private var cuts: [Int] = []                   // small pauses inside the open utterance (samples)
    private var last: Lang?                        // language of the previous sure utterance

    init(speaker: String, glossary: String, offset: Double, onLine: @escaping (Line) -> Void, onPartial: @escaping (String, String) -> Void) throws {
        self.speaker = speaker; self.glossary = glossary; self.offset = offset; self.onLine = onLine; self.onPartial = onPartial
        queue = DispatchQueue(label: "auto.\(speaker)", qos: .userInitiated)
        try LanguageID.load()
        for l in Lang.spoken { _ = try ModelStore.shared.get(l) }
        let onnx = try Data(contentsOf: URL(fileURLWithPath: ModelStore.dir + "/silero_vad.onnx"))
        vad = onnx.withUnsafeBytes { tinyasr_vad_new($0.bindMemory(to: UInt8.self).baseAddress, onnx.count) }
        guard vad != nil else { throw AppError(L("Không nạp được bộ phát hiện giọng nói")) }
    }

    deinit { tinyasr_vad_free(vad) }

    func waitUntilIdle() { queue.sync {} }

    func push(_ pcm: [Float]) {
        queue.async { [self] in
            rest += pcm
            var i = 0
            while rest.count - i >= Self.chunk { step(Array(rest[i..<i + Self.chunk])); i += Self.chunk }
            rest.removeFirst(i)
        }
    }

    func finish(_ done: @escaping () -> Void) {
        queue.async { [self] in
            utt += rest; rest = []
            close()
            done()
        }
    }

    private func step(_ x: [Float]) {
        let p = tinyasr_vad_chunk(vad, x)
        utt += x
        if !speaking {
            if p > 0.5 {
                speaking = true; speech = 1; silence = 0; cuts = []
                onPartial(speaker, "…")
            } else if utt.count > Self.rate * 2 / 5 {   // keep 0.4 s before speech starts
                let n = utt.count - Self.rate * 2 / 5
                utt.removeFirst(n); uttStart += n
            }
            return
        }
        if p > 0.35 {
            if silence >= 3 { cuts.append(utt.count - Self.chunk - silence * Self.chunk / 2) }
            speech += 1; silence = 0
        } else { silence += 1 }
        // the longer the utterance, the shorter the pause that ends it
        let sec = Double(utt.count) / Double(Self.rate), pause = Double(silence * Self.chunk) / Double(Self.rate)
        if pause >= (sec < 10 ? 0.6 : sec < 18 ? 0.35 : 0.15) || sec > 28 { close() }
    }

    private func close() {
        defer { uttStart += utt.count; utt = []; speaking = false; speech = 0; silence = 0; onPartial(speaker, "") }
        guard speaking, speech >= 6 else { return }     // under 0.2 s: a click, not a word
        let sec = Double(speech * Self.chunk) / Double(Self.rate)
        var main = last ?? .vi
        if let (l, p) = LanguageID.detect(utt) {
            // only a very short utterance ("ok", "sí") that could be either follows the one before it
            if last == nil || sec >= 1.5 || p >= 0.8 { main = l }
            if sec >= 1.5 { last = l }
        }
        for (r, lang) in split(main) {
            if ProcessInfo.processInfo.environment["MN_DEBUG"] != nil {
                print(String(format: "DBG %.1f-%.1f", Double(uttStart + r.lowerBound) / 16000, Double(uttStart + r.upperBound) / 16000), lang)
            }
            recognize(r, lang)
            if r.count >= Self.rate * 3 / 2 { last = lang }
        }
    }

    /// Speakers who follow each other without a real pause end up in one utterance: where a stretch of it between
    /// small pauses is clearly in another language, it is recognized by itself.
    private func split(_ main: Lang) -> [(Range<Int>, Lang)] {
        guard utt.count > Self.rate * 3, !cuts.isEmpty else { return [(0..<utt.count, main)] }
        var parts: [Range<Int>] = [], from = 0
        for c in cuts + [utt.count] where c - from >= Self.rate * 3 / 2 { parts.append(from..<c); from = c }
        if from < utt.count { // a short tail joins the last part
            let a = parts.popLast()?.lowerBound ?? 0
            parts.append(a..<utt.count)
        }
        guard parts.count > 1 else { return [(0..<utt.count, main)] }
        var out: [(Range<Int>, Lang)] = []
        for r in parts {
            var l = main
            if let (h, p) = LanguageID.detect(Array(utt[r])), p >= 0.9 { l = h }
            if let q = out.last, q.1 == l { out[out.count - 1].0 = q.0.lowerBound..<r.upperBound } else { out.append((r, l)) }
        }
        return out
    }

    private func recognize(_ range: Range<Int>, _ lang: Lang) {
        guard let r = try? Recognizer(speaker: speaker, lang: lang, glossary: glossary, offset: offset + Double(uttStart + range.lowerBound) / Double(Self.rate) - 0.5,
                                      onLine: { [onLine] l in var l = l; l.lang = lang.rawValue; onLine(l) }, onPartial: { _, _ in }) else { return }
        r.push([Float](repeating: 0, count: Self.rate / 2))   // half a second of quiet: speech at sample 0 is lost otherwise
        r.push(Array(utt[range]))
        r.finish {}
        r.waitUntilIdle()
    }
}
