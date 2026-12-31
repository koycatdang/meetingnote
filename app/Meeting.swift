import Foundation

func clock(_ s: Double) -> String {
    let t = max(0, Int(s))
    return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%02d:%02d", t / 60, t % 60)
}

/// The saved side of one meeting: a folder with the Markdown note and, if kept, the audio.
struct MeetingFile {
    /// `-folder <path>` at launch keeps meetings elsewhere, for trying the app without touching the real ones.
    static var root = UserDefaults.standard.string(forKey: "folder").map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("MeetingNotes")
    let folder: URL
    let started: Date
    var note: URL { folder.appendingPathComponent("bien-ban.md") }

    init(title: String, started: Date = Date(), root: URL = MeetingFile.root) throws {
        self.started = started
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HHmmss"
        let bad = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let safe = String(title.components(separatedBy: bad).joined(separator: "-").prefix(60)).trimmingCharacters(in: .whitespaces)
        folder = root.appendingPathComponent(f.string(from: started) + (safe.isEmpty ? "" : " " + safe))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    /// What an interrupted meeting is put together from. It is in the folder only while recording.
    struct Draft: Codable {
        var title: String, notes: String, lang: Lang, started: Date, elapsed: Double, lines: [Line]
        var pid = getpid()
        var attempts = 0
    }
    var draft: URL { folder.appendingPathComponent(".dang-ghi.json") }

    init(folder: URL, started: Date) { self.folder = folder; self.started = started }

    func write(_ d: Draft) throws { try JSONEncoder().encode(d).write(to: draft, options: .atomic) }

    /// Meetings cut off by a crash, a kill or a power cut, oldest first.
    static func interrupted(in root: URL = MeetingFile.root) -> [(MeetingFile, Draft)] {
        let dirs = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return dirs.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { dir in
            let u = dir.appendingPathComponent(".dang-ghi.json")
            guard let data = try? Data(contentsOf: u), let d = try? JSONDecoder().decode(Draft.self, from: data), !recording(d.pid) else { return nil }
            return (MeetingFile(folder: dir, started: d.started), d)
        }
    }

    /// Another copy of the app still at work on it. A process id alone may since belong to something else.
    private static func recording(_ pid: Int32) -> Bool {
        func name(_ p: Int32) -> String? { var b = [CChar](repeating: 0, count: 256); return proc_name(p, &b, 256) > 0 ? String(cString: b) : nil }
        guard pid != getpid(), let n = name(pid) else { return false }
        return n == name(getpid())
    }

    static func markdown(title: String, started: Date, duration: Double, notes: String, lines: [Line], summary: Summary? = nil) -> String {
        var s = "# \(title.isEmpty ? L("Cuộc họp") : title)\n\n- \(L("Bắt đầu")): \(started.formatted(date: .long, time: .shortened))\n- \(L("Thời lượng")): \(clock(duration))\n"
        if let summary { s += "\n## \(L("Tóm tắt")) (Claude)\n\n\(summary.markdown)\n" }
        s += "\n## \(L("Ghi chú"))\n\n\(notes.isEmpty ? L("_(trống)_") : notes)\n\n## \(L("Lời thoại"))\n\n"
        let ps = paragraphs(lines)
        s += ps.map { p in
            "**[\(clock(p.start))] \(speakerName(p.speaker))\(p.lang.isEmpty ? "" : " (\(p.lang))"):** " + p.text + (p.translation.map { "\n\n> " + $0 } ?? "")
        }.joined(separator: "\n\n")
        return s + (ps.isEmpty ? L("_(chưa có lời thoại)_") + "\n" : "\n")
    }
}

struct Paragraph { var speaker: String, lang: String, start: Double, text: String; var translation: String? }

/// Consecutive lines of one speaker read as one paragraph.
func paragraphs(_ lines: [Line]) -> [Paragraph] {
    var out: [Paragraph] = [], last: Line?
    for l in lines.sorted(by: { $0.start < $1.start }) {
        if let p = last, p.speaker == l.speaker, p.lang == l.lang, l.start - p.end < 3 { out[out.count - 1].text += " " + l.text }
        else { out.append(Paragraph(speaker: l.speaker, lang: l.lang, start: l.start, text: l.text)) }
        if let t = l.translation, t != l.text {
            out[out.count - 1].translation = [out[out.count - 1].translation, t.replacingOccurrences(of: "\n", with: " ")].compactMap { $0 }.joined(separator: " ")
        }
        last = l
    }
    return out
}
