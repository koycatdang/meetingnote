import AppKit

@MainActor
enum Support {
    static func licenses() { if let u = Bundle.main.url(forResource: "Licenses", withExtension: "txt") { NSWorkspace.shared.open(u) } }

    private static let defaults = UserDefaults.standard

    /// Settings of the builds from before the app had its permanent identifier.
    nonisolated static func bringSettings() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "settingsBrought") else { return }
        d.set(true, forKey: "settingsBrought")
        guard Bundle.main.bundleIdentifier != "local.meetingnote", let old = d.persistentDomain(forName: "local.meetingnote") else { return }
        for k in ["lang", "micUID", "glossary", "keepAudio", "filterEcho", "autoSummary", "summaryLang", "claudeModel", "claudeConsent"] where d.object(forKey: k) == nil {
            if let v = old[k] { d.set(v, forKey: k) }
        }
    }

    /// Run from the disk image or straight from Downloads, the app can neither update itself nor keep its permissions.
    static func askToInstall() {
        let p = Bundle.main.bundlePath
        guard p.hasPrefix("/Volumes/") || p.contains("/AppTranslocation/") else { return }
        let q = NSAlert()
        q.messageText = L("Hãy chuyển MeetingNote vào thư mục Ứng dụng")
        q.informativeText = L("App đang chạy từ bộ cài hoặc thư mục tải về nên không tự cập nhật được và có thể mất quyền ghi âm. Thoát app, kéo MeetingNote vào thư mục Ứng dụng rồi mở lại từ đó.")
        q.addButton(withTitle: L("Thoát")); q.addButton(withTitle: L("Để sau"))
        if q.runModal() == .alertFirstButtonReturn { NSApp.terminate(nil) }
    }

    private static var crashes: [URL] {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
        let all = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return all.filter { $0.lastPathComponent.hasPrefix("MeetingNote-") && $0.pathExtension == "ips" }.sorted { date($0) > date($1) }
    }
    private static func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }

    static func askAfterCrash() {
        let seen = defaults.object(forKey: "crashSeen") as? Date
        defaults.set(Date(), forKey: "crashSeen")
        guard let seen, let last = crashes.first, date(last) > seen else { return }
        let q = NSAlert()
        q.messageText = L("Lần trước MeetingNote bị tắt đột ngột")
        q.informativeText = L("Bạn có muốn tạo báo lỗi để gửi cho người phát triển không? Báo lỗi gồm nhật ký kỹ thuật và báo cáo của macOS, không có lời thoại, ghi chú hay ghi âm. App không tự gửi gì.")
        q.addButton(withTitle: L("Tạo báo lỗi")); q.addButton(withTitle: L("Không"))
        if q.runModal() == .alertFirstButtonReturn { report() }
    }

    /// Gathers the log and the latest crash reports into one file. The user looks at it and sends it, or not.
    static func report() {
        let fm = FileManager.default
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HHmmss"
        let name = "MeetingNote bao loi \(f.string(from: Date()))"
        let dir = fm.temporaryDirectory.appendingPathComponent(name)
        let out = (fm.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory).appendingPathComponent(name + ".zip")
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: dir) }
            for u in ["app.log", "app.1.log"].map(Log.folder.appendingPathComponent) + crashes.prefix(3) where fm.fileExists(atPath: u.path) {
                try fm.copyItem(at: u, to: dir.appendingPathComponent(u.lastPathComponent))
            }
            let i = Bundle.main.infoDictionary ?? [:]
            try "MeetingNote \(i["CFBundleShortVersionString"] ?? "?") (\(i["CFBundleVersion"] ?? "?"))\nmacOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
                .write(to: dir.appendingPathComponent("version.txt"), atomically: true, encoding: .utf8)
            let z = Process()
            z.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); z.arguments = ["-c", "-k", "--keepParent", dir.path, out.path]
            try z.run(); z.waitUntilExit()
            guard z.terminationStatus == 0 else { throw AppError(L("Không tạo được file nén")) }
            NSWorkspace.shared.activateFileViewerSelecting([out])
        } catch { AppDelegate.model.message = L("Không tạo được báo lỗi: \(error.localizedDescription)"); return }
        guard let s = Bundle.main.object(forInfoDictionaryKey: "MNSupportURL") as? String, let url = URL(string: s) else { return }
        let q = NSAlert()
        q.messageText = L("Đã tạo báo lỗi trong thư mục Tải về")
        q.informativeText = L("Hãy xem qua nội dung trước. Trang báo lỗi là công khai: ai cũng đọc được những gì bạn gửi lên đó.")
        q.addButton(withTitle: L("Mở trang báo lỗi")); q.addButton(withTitle: L("Đóng"))
        if q.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(url) }
    }
}
