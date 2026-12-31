import Foundation

/// What happened, for finding faults later: never titles, notes, transcript or audio.
enum Log {
    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/MeetingNote")
    private static let queue = DispatchQueue(label: "log")
    /// Error texts of the system may quote a file's name, which holds the meeting's title: keep the code only.
    static func code(_ e: Error) -> String {
        if let e = e as? AppError { return e.msg }
        let n = e as NSError
        return "\(n.domain) \(n.code)"
    }
    static func write(_ s: String) {
        let at = Date()
        queue.async {
            let fm = FileManager.default, f = folder.appendingPathComponent("app.log")
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if let n = try? fm.attributesOfItem(atPath: f.path)[.size] as? Int, n > 1_000_000 {
                let old = folder.appendingPathComponent("app.1.log")
                try? fm.removeItem(at: old); try? fm.moveItem(at: f, to: old)
            }
            if !fm.fileExists(atPath: f.path) { fm.createFile(atPath: f.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
            guard let h = try? FileHandle(forWritingTo: f) else { return }
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: Data("\(at.ISO8601Format()) [\(getpid())] \(s)\n".utf8))
        }
    }
}
