import Foundation

@main
enum Entry {
    static func main() {
        let a = CommandLine.arguments
        // MeetingNote --file <audio> --lang auto|vi|en|es --out <folder> [--glossary <file>] [--translate vi|en|es] [--summarize]
        if let i = a.firstIndex(of: "--file"), i + 1 < a.count { exit(headless(a, a[i + 1])) }
        Support.bringSettings()
        MeetingNoteApp.main()
    }

    static func headless(_ a: [String], _ path: String) -> Int32 {
        func opt(_ k: String) -> String? { a.firstIndex(of: k).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
        do {
            guard let lang = Lang(rawValue: opt("--lang") ?? "auto") else { throw AppError("--lang auto|vi|en|es") }
            let glossary = try opt("--glossary").map { try String(contentsOfFile: $0, encoding: .utf8) } ?? ""
            let url = URL(fileURLWithPath: path)
            let title = url.deletingPathExtension().lastPathComponent
            let f = try MeetingFile(title: title, root: opt("--out").map { URL(fileURLWithPath: $0) } ?? MeetingFile.root)
            var lines: [Line] = [], n = 0
            let r = try makeListener(speaker: "Ghi âm", lang: lang, glossary: glossary, offset: 0, onLine: { lines.append($0) }, onPartial: { _, _ in })
            try readAudio(url) { r.push($0); n += $0.count; r.waitUntilIdle() }
            r.finish {}; r.waitUntilIdle()
            if let to = opt("--translate").flatMap(Lang.init(rawValue:)) {
                let todo = lines.indices.filter { lines[$0].lang != to.rawValue }
                for s in stride(from: 0, to: todo.count, by: 40) {
                    let part = Array(todo[s..<min(s + 40, todo.count)])
                    for (k, t) in try Claude.translate(part.map { lines[$0].text }, to: to) { lines[part[k]].translation = t }
                }
            }
            let sum = a.contains("--summarize") ? try Claude.summarize(title: title, notes: "", lines: lines, in: .vi) : nil
            try MeetingFile.markdown(title: title, started: f.started, duration: Double(n) / 16000, notes: "", lines: lines, summary: sum)
                .write(to: f.note, atomically: true, encoding: .utf8)
            print(f.note.path)
            return 0
        } catch { FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8)); return 1 }
    }
}
