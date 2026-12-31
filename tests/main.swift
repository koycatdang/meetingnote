// Drives the real recording code with audio from files instead of devices. Run by tests/run.sh.
import AVFoundation
import PDFKit
import SwiftUI
import Translation

setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "  ok   \(what)" : "  FAIL \(what)"); if !ok { failures += 1 } }
let args = CommandLine.arguments
func seconds(_ u: URL) -> Double { (try? AVAudioFile(forReading: u)).map { Double($0.length) / $0.processingFormat.sampleRate } ?? -1 }
func footprint() -> Double {
    var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
    return Double(i.phys_footprint) / 1e6
}

final class FakeMic: MicCapture { override func start() throws {}; override func stop() {}; override func revive() {}; override func wake() {} }
final class FakeSystem: SystemCapture {
    override func start(_ done: @escaping (Error?) -> Void) { done(nil) }
    override func stop() {}; override func revive() {}; override func wake() {}
}

/// Plays `mic` and `sys` in a loop into a recording. fast: as quickly as the recognizers follow, on a clock of its own.
@MainActor func record(mic: String, sys: String, length: Double, fast: Bool, then: @escaping (Model) -> Void) throws -> Model {
    func load(_ p: String) throws -> [Float] { var x: [Float] = []; try readAudio(URL(fileURLWithPath: p)) { x += $0 }; return x }
    let a = try load(mic), b = try load(sys)
    let m = Model(), fm = FakeMic(), fs = FakeSystem()
    m.makeMic = { fm }; m.makeSystem = { fs }
    let base = ProcessInfo.processInfo.systemUptime
    var fed = 0.0
    if fast { m.now = { base + fed } }
    m.title = "Thử"
    m.begin(micAllowed: true)
    guard m.state == .recording else { print("not recording:", m.message ?? ""); exit(2) }
    let chans = m.channels, t0 = m.now()
    Thread.detachNewThread {
        let step = 1600
        var n = 0
        func part(_ x: [Float]) -> [Float] { (0..<step).map { x[(n + $0) % x.count] } }
        while Double(n) / 16000 < length {
            let at = t0 + Double(n) / 16000
            fs.onAudio?(part(b), at); fm.onAudio?(part(a), at)
            n += step
            if fast {
                if n % 160_000 == 0 { chans.forEach { $0.waitUntilIdle() }; let s = Double(n) / 16000; DispatchQueue.main.sync { fed = s } }
                if n % (16000 * 1200) == 0 { DispatchQueue.main.sync { print(String(format: "  %5.0f min  %4d lines  %.0f MB", Double(n) / 960_000, m.lines.count, footprint())) } }
            } else { let d = t0 + Double(n) / 16000 - ProcessInfo.processInfo.systemUptime; if d > 0 { Thread.sleep(forTimeInterval: d) } }
        }
        DispatchQueue.main.async { m.stop { then(m) } }
    }
    return m
}

@MainActor func library(_ tmp: URL) throws {
    print("library")
    let root = tmp.appendingPathComponent("library"); MeetingFile.root = root
    let a = try MeetingFile(title: "Hop dong", started: Date(timeIntervalSince1970: 1_780_000_000)), b = try MeetingFile(title: "Khac", started: Date(timeIntervalSince1970: 1_790_000_000))
    // one from version 0.2, which kept only the note
    try """
    # Họp hợp đồng

    - Bắt đầu: 28 tháng 5, 2026
    - Thời lượng: 1:02:03

    ## Tóm tắt (Claude)

    Bàn về Đà Nẵng.

    ### Quyết định

    - Ký tuần sau

    ### Việc cần làm

    - Gửi bản nháp (An, thứ hai)

    ## Ghi chú

    - [00:05] Quyết định: ký

    ## Lời thoại

    **[00:05] Người khác (vi):** Chào mọi người.

    > Hello everyone.

    **[01:02:00] Tôi (en):** See you.

    """.write(to: a.note, atomically: true, encoding: .utf8)
    let r = MeetingFile.read(a.folder)!
    check(r.title == "Họp hợp đồng" && r.elapsed == 3723 && r.notes == "- [00:05] Quyết định: ký", "an old note: title, length, notes")
    check(r.lines.count == 2 && r.lines[0].speaker == "Người khác" && r.lines[0].translation == "Hello everyone." && r.lines[1].start == 3720 && r.lines[1].lang == "en", "its lines and translation")
    check(r.summary?.overview == "Bàn về Đà Nẵng." && r.summary?.decisions == ["Ký tuần sau"] && r.summary?.actions.count == 1, "its summary")

    func from(_ t: String, _ l: String = "") -> Lang { AppleTranslate.source(Line(speaker: "Tôi", start: 0, end: 1, text: t, lang: l)) }
    check(from("Chúng ta bắt đầu họp nhé") == .vi && from("Let us start the meeting now") == .en && from("Vamos a empezar la reunión ahora") == .es, "the language of a line from its words")
    check(from("ok", "es") == .es, "the language heard comes first")

    let m = Model()
    m.open(a.folder.standardizedFileURL)
    check(m.lines.count == 2 && !FileManager.default.fileExists(atPath: a.record.path), "opening writes nothing")
    m.edit(m.lines[0].id, "Chào cả nhà."); m.rename(m.lines[0].id, to: "Bình", all: true)
    let again = MeetingFile.read(a.folder)!
    check(again.lines[0].text == "Chào cả nhà." && again.lines[0].speaker == "Bình" && again.lines[0].translation == nil && again.lines[1].speaker == "Tôi", "a corrected line and a speaker's name are kept")
    check(again.summary != nil && again.elapsed == 3723, "the rest stays")
    let note = try String(contentsOf: a.note, encoding: .utf8)
    check(note.contains("Bình (vi):** Chào cả nhà."), "the note follows")
    try (note + "sửa tay\n").write(to: a.note, atomically: true, encoding: .utf8)
    m.notes += "\nthêm"; m.saveNow()
    let aside = a.folder.appendingPathComponent("bien-ban (sửa ngoài app).md")
    check((try? String(contentsOf: aside, encoding: .utf8))?.hasSuffix("sửa tay\n") == true, "a note changed elsewhere is set aside")
    m.notes += "\nnữa"; m.saveNow()
    check(try FileManager.default.contentsOfDirectory(atPath: a.folder.path).filter { $0.hasPrefix("bien-ban") }.count == 2, "only once")
    m.open(b.folder); check(m.file?.folder == a.folder.standardizedFileURL && m.message != nil, "a folder without a meeting leaves the screen as it is")

    try "# Khác\n\n## Lời thoại\n\n**[00:01] Tôi (es):** mañana\n".write(to: b.note, atomically: true, encoding: .utf8)
    let items = Library.scan(root)
    check(items.map(\.title) == ["Khác", "Họp hợp đồng"], "newest first")
    try b.write(.init(title: "", notes: "", lang: .auto, started: Date(), elapsed: 0, lines: []))
    check(Library.scan(root).count == 1, "one still being recorded is not listed")
    let l = m.library, until = Date() + 5
    while l.items.isEmpty, Date() < until { RunLoop.main.run(until: Date() + 0.05) }
    check(l.found("DONG binh").count == 1 && l.found("da nang").count == 1 && l.found("mango").isEmpty, "search without accents, in any order")

    print("export")
    var long = m.current!; long.lines = (0..<400).map { Line(speaker: $0 % 2 == 0 ? "Tôi" : "Người khác", start: Double($0) * 5, end: Double($0) * 5 + 4, text: "Câu số \($0) nói về hợp đồng và lịch họp tuần sau.", lang: "vi") }
    for k in Export.Kind.allCases { try Export.data(long, k).write(to: tmp.appendingPathComponent("x." + (k == .pdf ? "pdf" : "docx"))) }
    let pdf = PDFDocument(url: tmp.appendingPathComponent("x.pdf"))!
    check(pdf.pageCount > 5 && pdf.string!.contains("Câu số 399") && pdf.string!.contains("Câu số 0 "), "PDF has every line, \(pdf.pageCount) pages")
    let docx = try NSAttributedString(url: tmp.appendingPathComponent("x.docx"), options: [:], documentAttributes: nil).string
    check(docx.contains("Câu số 399") && docx.contains("Họp hợp đồng"), "Word opens with every line")

    print("playback")
    let quiet = tmp.appendingPathComponent("a.m4a"), pl = Player()     // the silent file made above
    func run(_ s: Double) { RunLoop.main.run(until: Date() + s) }
    pl.play([quiet], from: 1); run(1.5)
    check(pl.playing && pl.time > 1.8 && pl.time < 2.8, String(format: "plays from a given second (at %.1f s)", pl.time))
    pl.toggle([quiet]); let at = pl.time; run(0.5); check(!pl.playing && pl.time == at, "pauses")
    pl.play([quiet], from: 9.5); run(1.5); check(!pl.playing && pl.time == 0, "goes back to the start at the end")

    print("call detection")
    check(CallWatch.name(of: ["com.apple.voicememos", "com.microsoft.teams2"]) == "Teams" && CallWatch.name(of: ["io.github.koycatdang.meetingnote"]) == nil, "meeting apps are told from others")
}

@MainActor func unit(_ tmp: URL) throws {
    print("audio file")
    let u = tmp.appendingPathComponent("a.m4a"), raw = tmp.appendingPathComponent("a.aac")
    let w = try AudioWriter(u)
    // silence with one click at exactly 5 s
    var x = [Float](repeating: 0, count: 160_000); for i in 0..<160 { x[80_000 + i] = i % 8 < 4 ? 0.8 : -0.8 }
    for i in stride(from: 0, to: x.count, by: 1000) { w.write(Array(x[i..<i + 1000])) }
    check(!FileManager.default.fileExists(atPath: u.path) && FileManager.default.fileExists(atPath: raw.path), "records to .aac")
    w.close()
    check(FileManager.default.fileExists(atPath: u.path) && !FileManager.default.fileExists(atPath: raw.path), "closed as .m4a, .aac gone")
    var y: [Float] = []; try readAudio(u) { y += $0 }
    let at = Double(y.firstIndex { abs($0) > 0.3 } ?? 0) / 16000
    check(abs(at - 5) < 0.02, "sound stays in its place (\(at) s, wanted 5)")
    check(abs(Double(y.count) / 16000 - 10) < 0.2, "length \(Double(y.count) / 16000) s, wanted 10")
    var z = 0; try readAudio(u, from: 4) { z += $0.count }
    check(abs(z - (y.count - 64000)) < 200, "reads from a given second")

    let w2 = try AudioWriter(tmp.appendingPathComponent("b.m4a"))
    for _ in 0..<100 { w2.write((0..<1600).map { _ in Float.random(in: -0.3...0.3) }) }
    w2.close()
    // a stream cut in the middle of a packet
    let w3 = try AudioWriter(tmp.appendingPathComponent("c.m4a"))
    for _ in 0..<100 { w3.write((0..<1600).map { _ in Float.random(in: -0.3...0.3) }) }
    w3.sync()
    let cut = try Data(contentsOf: tmp.appendingPathComponent("c.aac")).dropLast(37), d = tmp.appendingPathComponent("d.aac")
    try cut.write(to: d)
    let fixed = try AudioWriter.finalize(d)
    check(seconds(fixed) > 9, "a stream cut mid-packet is closed (\(seconds(fixed)) s of 10)")
    let empty = tmp.appendingPathComponent("e.aac"); try Data().write(to: empty)
    check((try? AudioWriter.finalize(empty)) == nil && FileManager.default.fileExists(atPath: empty.path), "an unreadable file is refused and left alone")

    print("interrupted meetings")
    let root = tmp.appendingPathComponent("meetings")
    let f = try MeetingFile(title: "x", root: root), line = Line(speaker: "Tôi", start: 1, end: 2, text: "xin chào", lang: "vi")
    var draft = MeetingFile.Draft(title: "x", notes: "n", lang: .auto, started: f.started, elapsed: 3, lines: [line])
    try f.write(draft)
    check(MeetingFile.interrupted(in: root).first?.1.lines.first?.text == "xin chào", "a draft is found and read back")
    draft.pid = getppid(); try f.write(draft)
    check(MeetingFile.interrupted(in: root).count == 1, "a process id now used by another program does not hide it")
    try Data("{".utf8).write(to: f.draft)
    check(MeetingFile.interrupted(in: root).isEmpty, "a broken draft is skipped")

    print("echo lines")
    let o = Line(speaker: "Người khác", start: 10, end: 14, text: "Chúng ta họp lại vào thứ hai tuần sau nhé")
    check(isEcho(Line(speaker: "Tôi", start: 10.2, end: 14.3, text: "chúng ta họp lại vào thứ hai tuần sau"), of: [o]), "a copy of the others is dropped")
    check(!isEcho(Line(speaker: "Tôi", start: 10.2, end: 14.3, text: "tôi sẽ gửi báo cáo trước chiều nay"), of: [o]), "my own words over theirs stay")
    check(!isEcho(Line(speaker: "Tôi", start: 60, end: 64, text: o.text), of: [o]), "repeating them later stays")

    try library(tmp)

    print("stalled sources")
    let p = Pulse(); check(!p.stalled(), "a source that just delivered is left alone")
}

MainActor.assumeIsolated {
    do {
        switch args.count > 1 ? args[1] : "" {
        case "unit":
            try unit(URL(fileURLWithPath: args[2])); exit(failures == 0 ? 0 : 1)
        case "record":  // root mic sys seconds fast|live
            MeetingFile.root = URL(fileURLWithPath: args[2])
            let began = Date()
            _ = try record(mic: args[3], sys: args[4], length: Double(args[5])!, fast: args[6] == "fast") { m in
                if args.count > 7 {     // the disk is full: args[7] is the file to remove to make room
                    check(m.unsaved && m.lines.count > 0, "full disk: kept in memory, \(m.lines.count) lines")
                    m.newMeeting(); check(m.lines.count > 0, "a new meeting does not throw it away")
                    try! FileManager.default.removeItem(atPath: args[7])
                    DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                        check(!m.unsaved && !FileManager.default.fileExists(atPath: m.file!.draft.path), "saved by itself once there is room")
                        let note = (try? String(contentsOf: m.file!.note, encoding: .utf8)) ?? ""
                        check(note.contains(m.lines.last!.text), "the note has the last line")
                        check(seconds(m.file!.folder.appendingPathComponent("toi.m4a")) > 1, "audio up to the full disk is closed")
                        exit(failures == 0 ? 0 : 1)
                    }
                    return
                }
                let d = m.file!.folder, len = Double(args[5])!
                for n in ["toi.m4a", "nguoi-khac.m4a"] { let s = seconds(d.appendingPathComponent(n)); check(abs(s - len) < 1, "\(n): \(Int(s)) s of \(Int(len))") }
                check(!FileManager.default.fileExists(atPath: m.file!.draft.path), "nothing left over")
                check((m.lines.map(\.end).max() ?? 0) > len - 60, "transcribed to the end, \(m.lines.count) lines")
                print(String(format: "  took %.0f s, %.0f MB", Date().timeIntervalSince(began), footprint()), m.message ?? "")
                exit(failures == 0 ? 0 : 1)
            }
        case "translate":   // root mic sys: macOS translates while recording, also after its window was closed for a while
            MeetingFile.root = URL(fileURLWithPath: args[2])
            Task { @MainActor in
                let have = LanguageAvailability()
                for l in ["vi", "en"] where await have.status(from: .init(identifier: l), to: .init(identifier: "es")) != .installed {
                    print("  skipped: this Mac does not have the languages (System Settings → Translation Languages)"); exit(0)
                }
                _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory)
                let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 200, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false
                var m: Model!, seen: [UUID: Double] = [:], waits: [Double] = [], closedLines = 0
                @MainActor func show() { w.contentView = NSHostingView(rootView: Text("test").appleTranslation(m.apple)); w.orderFront(nil) }
                func open(_ l: Line) -> Bool { l.translation == nil && l.lang != "es" }
                m = try record(mic: args[3], sys: args[4], length: 30, fast: false) { m in
                    let ended = m.now()
                    Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { t in MainActor.assumeIsolated {
                        guard !m.lines.contains(where: open) || m.now() - ended > 20 else { return }
                        t.invalidate()
                        print(String(format: "  %.1f s after the end: %d not translated, busy %@", m.now() - ended, m.lines.filter(open).count, "\(m.translating)"))
                        check(!m.lines.isEmpty && !m.lines.contains(where: open), "every line not yet in Spanish is translated, \(m.lines.filter { $0.translation != nil }.count) of \(m.lines.count)")
                        check(m.lines.contains { $0.translation != $0.text }, "into something else than they were")
                        check(closedLines > 0, "\(closedLines) waited for the closed window")
                        let note = (try? String(contentsOf: m.file!.note, encoding: .utf8)) ?? ""
                        check(m.lines.last { $0.translation != nil }.map { note.contains($0.translation!) } ?? false, "the note has the last translation")
                        print(String(format: "  shown after %.1f s in the middle, %.1f s at most", waits.sorted()[waits.count / 2], waits.max()!), m.message ?? "")
                        exit(failures == 0 ? 0 : 1)
                    } }
                }
                m.translator = .apple; m.translateTo = .es; show()
                let began = m.now()
                Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in MainActor.assumeIsolated {
                    let at = m.now() - began, shut = at > 8 && at < 18
                    if shut, w.isVisible { w.contentView = nil; w.orderOut(nil) }
                    if !shut, !w.isVisible { closedLines = m.lines.filter(open).count; show() }
                    for l in m.lines {
                        if open(l) { if seen[l.id] == nil { seen[l.id] = shut ? .nan : at } }
                        else if let s = seen[l.id], s >= 0 { waits.append(at - s); seen[l.id] = -1 }
                    }
                } }
            }
        case "call":    // png: what the offer to record looks like, and who is using a microphone now
            print("  using a microphone:", CallWatch.usingMicrophone())
            _ = NSApplication.shared
            let w = CallWatch(Model()); w.ask("Zoom")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                let v = w.panel!.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
                v.cacheDisplay(in: v.bounds, to: r)
                try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2])); exit(0)
            }
        case "recover": // root
            MeetingFile.root = URL(fileURLWithPath: args[2])
            let m = Model(); m.recover()
            Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in MainActor.assumeIsolated {
                guard m.state == .idle else { return }
                print("  \(m.message ?? "nothing to recover") lines \(m.lines.count), last ends \(Int(m.lines.map(\.end).max() ?? 0)) s, length \(Int(m.elapsed)) s")
                if let d = m.file?.folder { for n in ["toi", "nguoi-khac"] { print("  \(n).m4a \(seconds(d.appendingPathComponent(n + ".m4a"))) s") } }
                exit(0)
            } }
        default: print("unit <tmp> | record <root> <mic> <sys> <seconds> fast|live [file filling the disk] | translate <root> <mic> <sys> | recover <root>"); exit(2)
        }
    } catch { print("error:", error.localizedDescription); exit(2) }
}
RunLoop.main.run()
