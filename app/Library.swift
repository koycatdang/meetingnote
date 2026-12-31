import CryptoKit
import SwiftUI

/// Everything about a finished meeting. The Markdown note beside it is written from this, for reading elsewhere.
struct Record: Codable {
    var title: String, notes: String, lang: Lang, started: Date, elapsed: Double, lines: [Line]
    var summary: Summary?
    var note: String?       // fingerprint of the Markdown note as the app wrote it
}

func fingerprint(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

extension MeetingFile {
    var record: URL { folder.appendingPathComponent(".cuoc-hop.json") }
    static let audioNames = ["toi.m4a", "nguoi-khac.m4a", "toi.aac", "nguoi-khac.aac"]
    var audio: [URL] { Self.audioNames.map(folder.appendingPathComponent).filter { FileManager.default.fileExists(atPath: $0.path) } }

    /// Writes the note. One that was changed outside the app since `known` is first set aside, never overwritten.
    func writeNote(_ text: String, known: inout String?) throws {
        let new = Data(text.utf8)
        if let there = try? Data(contentsOf: note) {
            let now = fingerprint(there)
            if now == fingerprint(new) { known = now; return }
            if let k = known, k != now {
                var n = 1, aside: URL
                repeat { aside = folder.appendingPathComponent("bien-ban (sửa ngoài app\(n == 1 ? "" : " \(n)")).md"); n += 1 } while FileManager.default.fileExists(atPath: aside.path)
                try FileManager.default.copyItem(at: note, to: aside)
            }
        }
        try new.write(to: note, options: .atomic)
        known = fingerprint(new)
    }

    /// A finished meeting from its folder; one from before records were kept is read back from its note.
    static func read(_ folder: URL) -> Record? {
        let f = MeetingFile(folder: folder, started: Date())
        if let d = try? Data(contentsOf: f.record), let r = try? JSONDecoder().decode(Record.self, from: d) { return r }
        guard let d = try? Data(contentsOf: f.note), let s = String(data: d, encoding: .utf8) else { return nil }
        var r = parse(s); r.note = fingerprint(d)
        r.started = date(folder) ?? .distantPast
        return r
    }

    static func date(_ folder: URL) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HHmmss"
        return f.date(from: String(folder.lastPathComponent.prefix(17)))
    }

    private static func seconds(_ s: Substring) -> Double { s.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) } }

    static func parse(_ s: String) -> Record {
        var r = Record(title: "", notes: "", lang: .auto, started: .distantPast, elapsed: 0, lines: [])
        var part = "", notes: [String] = [], sum: [String] = []
        for l in s.components(separatedBy: "\n") {
            if l.hasPrefix("# "), part.isEmpty, r.title.isEmpty { r.title = String(l.dropFirst(2)); continue }
            if l.hasPrefix("- Thời lượng: ") { r.elapsed = seconds(l.dropFirst(14)); continue }
            if ["## Tóm tắt (Claude)", "## Ghi chú", "## Lời thoại"].contains(l) { part = l; continue }
            switch part {
            case "## Ghi chú": notes.append(l)
            case "## Tóm tắt (Claude)": sum.append(l)
            case "## Lời thoại":
                if let m = l.wholeMatch(of: #/\*\*\[([0-9:]+)\] (.+?)(?: \((vi|en|es)\))?:\*\* (.*)/#) {
                    let at = seconds(m.1)
                    r.lines.append(Line(speaker: String(m.2), start: at, end: at, text: String(m.4), lang: m.3.map(String.init) ?? ""))
                } else if l.hasPrefix("> "), !r.lines.isEmpty { r.lines[r.lines.count - 1].translation = String(l.dropFirst(2)) }
            default: break
            }
        }
        let n = notes.joined(separator: "\n").trimmingCharacters(in: .newlines)
        r.notes = n == "_(trống)_" ? "" : n
        if !sum.isEmpty {
            var x = Summary(overview: "", decisions: [], actions: [], questions: []), at = ""
            for l in sum where !l.isEmpty {
                if l.hasPrefix("### ") { at = String(l.dropFirst(4)); continue }
                let t = l.hasPrefix("- ") ? String(l.dropFirst(2)) : l
                switch at {
                case "Quyết định": x.decisions.append(t)
                case "Việc cần làm": x.actions.append(.init(task: t, owner: "", due: ""))
                case "Câu hỏi còn mở": x.questions.append(t)
                default: x.overview += (x.overview.isEmpty ? "" : "\n") + t
                }
            }
            r.summary = x
        }
        return r
    }
}

/// Lower case without accents, so that "hop dong" finds "Hợp đồng".
func plain(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil).replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "d")
}

@MainActor
final class Library: ObservableObject {
    struct Item: Identifiable, Equatable {
        var id: URL { folder }
        let folder: URL, title: String, started: Date, elapsed: Double
        fileprivate let text: String, stamp: Date
    }
    @Published private(set) var items: [Item] = []
    private var running = false, again = false

    func refresh() {
        if running { again = true; return }
        running = true
        let had = Dictionary(uniqueKeysWithValues: items.map { ($0.folder, $0) }), root = MeetingFile.root
        Task {
            let new = await Task.detached(priority: .utility) { Self.scan(root, had) }.value
            if new != self.items { self.items = new }
            self.running = false
            if self.again { self.again = false; self.refresh() }
        }
    }

    nonisolated static func scan(_ root: URL, _ had: [URL: Item] = [:]) -> [Item] {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return dirs.compactMap { d -> Item? in
            let folder = d.standardizedFileURL, f = MeetingFile(folder: folder, started: Date())
            guard !fm.fileExists(atPath: f.draft.path),     // still being recorded, or about to be restored
                  let stamp = (try? fm.attributesOfItem(atPath: f.note.path))?[.modificationDate] as? Date else { return nil }
            if let i = had[folder], i.stamp == stamp { return i }
            guard let r = MeetingFile.read(folder) else { return nil }
            let text = ([r.title, r.notes, r.summary?.markdown ?? ""] + r.lines.flatMap { [$0.speaker, $0.text, $0.translation ?? ""] }).joined(separator: "\n")
            return Item(folder: folder, title: r.title == "Cuộc họp" ? "" : r.title, started: r.started, elapsed: r.elapsed, text: plain(text), stamp: stamp)
        }.sorted { $0.started > $1.started }
    }

    /// Meetings that have every word asked for, anywhere.
    func found(_ query: String) -> [Item] {
        let words = plain(query).split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? items : items.filter { i in words.allSatisfy { i.text.contains($0) } }
    }
}
