import Foundation

enum Lang: String, CaseIterable, Identifiable, Codable {
    case auto, vi, en, es
    static let spoken: [Lang] = [.vi, .en, .es]
    var id: String { rawValue }
    var label: String { ["auto": L("Tự động"), "vi": "Việt", "en": "English", "es": "Español"][rawValue]! }
    var english: String { ["vi": "Vietnamese", "en": "English", "es": "Spanish"][rawValue] ?? "Vietnamese" }
    var pack: String { self == .vi ? "vi" : self == .es ? "en-es-it-pt" : "en-ru-uk" }
}

/// Turns one channel's 16 kHz audio into lines.
protocol Listener: AnyObject {
    func push(_ pcm: [Float])
    /// Flushes the last words, then calls `done`.
    func finish(_ done: @escaping () -> Void)
    func waitUntilIdle()
}

func makeListener(speaker: String, lang: Lang, glossary: String, offset: Double,
                  onLine: @escaping (Line) -> Void, onPartial: @escaping (String, String) -> Void) throws -> Listener {
    lang == .auto
        ? try AutoRecognizer(speaker: speaker, glossary: glossary, offset: offset, onLine: onLine, onPartial: onPartial)
        : try Recognizer(speaker: speaker, lang: lang, glossary: glossary, offset: offset, onLine: onLine, onPartial: onPartial)
}

struct Line: Identifiable, Equatable, Codable {
    private enum CodingKeys: String, CodingKey { case speaker, start, end, text, lang, translation }
    let id = UUID()
    var speaker: String
    var start: Double
    var end: Double
    var text: String
    var lang = ""   // set only when it was detected
    var translation: String?
}

struct AppError: LocalizedError {
    let msg: String
    init(_ m: String) { msg = m }
    var errorDescription: String? { msg }
}

/// Loaded model packs, kept for the life of the app.
final class ModelStore {
    static let shared = ModelStore()
    private var loaded: [String: OpaquePointer] = [:]
    private let lock = NSLock()

    static var dir: String {
        if let r = Bundle.main.resourcePath, FileManager.default.fileExists(atPath: r + "/models/vi.tzf") { return r + "/models" }
        return FileManager.default.currentDirectoryPath + "/models"
    }

    func get(_ lang: Lang) throws -> OpaquePointer {
        lock.lock(); defer { lock.unlock() }
        if let m = loaded[lang.pack] { return m }
        var err = [CChar](repeating: 0, count: 512)
        guard let m = tinyasr_load_file("\(Self.dir)/\(lang.pack).tzf", "\(Self.dir)/silero_vad.onnx", &err, err.count) else {
            throw AppError(L("Không nạp được model \(lang.pack): \(String(cString: err))"))
        }
        tinyasr_set_threads(m, 4)
        loaded[lang.pack] = m
        return m
    }
}

/// One audio channel turned into lines of text. All model work runs on its own queue.
final class Recognizer: Listener {
    private struct Word: Decodable { let text: String; let start: Double; let end: Double; var join: Bool? }
    private struct Event: Decodable { let type: String; var words: [Word]?; var open: [Word]?; var tail: [Word]? }

    let speaker: String
    private let queue: DispatchQueue
    private var session: OpaquePointer?
    private let offset: Double
    private let onLine: (Line) -> Void
    private let onPartial: (String, String) -> Void

    init(speaker: String, lang: Lang, glossary: String, offset: Double,
         onLine: @escaping (Line) -> Void, onPartial: @escaping (String, String) -> Void) throws {
        self.speaker = speaker; self.offset = offset; self.onLine = onLine; self.onPartial = onPartial
        queue = DispatchQueue(label: "asr.\(speaker)", qos: .userInitiated)
        var err = [CChar](repeating: 0, count: 512)
        session = tinyasr_session_new(try ModelStore.shared.get(lang), lang.rawValue,
                                      { ProcessInfo.processInfo.systemUptime }, 0, 0, &err, err.count)
        guard session != nil else { throw AppError(String(cString: err)) }
        if !glossary.isEmpty { tinyasr_session_set_phrases(session, glossary, 0) }
    }

    deinit { tinyasr_session_free(session) }

    func push(_ pcm: [Float]) {
        queue.async { [self] in
            guard session != nil else { return }
            handle(pcm.withUnsafeBufferPointer { tinyasr_session_push(session, $0.baseAddress, $0.count) })
        }
    }

    /// Flushes the last words, then calls `done` on the recognizer's queue.
    func finish(_ done: @escaping () -> Void) {
        queue.async { [self] in
            if session != nil {
                handle(tinyasr_session_finish(session))
                tinyasr_session_free(session); session = nil
            }
            onPartial(speaker, "")
            done()
        }
    }

    func waitUntilIdle() { queue.sync {} }

    private func join(_ ws: [Word]) -> String {
        ws.reduce(into: "") { s, w in s += (s.isEmpty || w.join == true ? "" : " ") + w.text }
    }

    private func handle(_ json: UnsafePointer<CChar>?) {
        guard let json, json[0] != 0,
              let events = try? JSONDecoder().decode([Event].self, from: Data(bytes: json, count: strlen(json))) else { return }
        for e in events {
            if e.type == "commit", let ws = e.words, !ws.isEmpty {
                // a long pause inside one commit starts a new line
                var part: [Word] = []
                func flush() {
                    guard let a = part.first, let b = part.last else { return }
                    onLine(Line(speaker: speaker, start: offset + a.start, end: offset + b.end, text: join(part)))
                    part = []
                }
                for w in ws {
                    if let l = part.last, w.start - l.end > 2 { flush() }
                    part.append(w)
                }
                flush()
            } else if e.type == "partial" {
                onPartial(speaker, join((e.open ?? []) + (e.tail ?? [])))
            }
        }
    }
}
