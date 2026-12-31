import AVFoundation
import SwiftUI

@MainActor
final class Model: ObservableObject {
    enum State { case idle, starting, recording, finishing }
    @Published var state = State.idle
    @Published var title = "" { didSet { if title != oldValue { dirty = true } } }
    @Published var notes = "" { didSet { dirty = true } }
    @Published var lines: [Line] = []
    @Published var partial: [String: String] = [:]
    @Published var elapsed = 0.0
    @Published var levels: [String: Float] = [:]
    @Published var message: String?
    @Published var warning: String?
    @Published var lang = Lang(rawValue: UserDefaults.standard.string(forKey: "lang") ?? "") ?? .auto {
        didSet {
            UserDefaults.standard.set(lang.rawValue, forKey: "lang")
            if state == .recording, lang != oldValue {
                for c in channels { c.switchTo(lang) { e in Task { @MainActor in self.message = e.localizedDescription } } }
            }
        }
    }

    @Published var mics = Devices.microphones
    @Published var micUID = UserDefaults.standard.string(forKey: "micUID") ?? "" { didSet {
        UserDefaults.standard.set(micUID, forKey: "micUID"); mic?.uid = micUID
    } }
    @Published var checking = false
    @Published var recovering = false
    private var watch: Devices.Watch?

    // replaced in tests
    var now: () -> Double = { ProcessInfo.processInfo.systemUptime }
    var makeMic: () -> MicCapture = MicCapture.init
    var makeSystem: () -> SystemCapture = SystemCapture.init

    init() {
        watch = Devices.Watch { [weak self] in Task { @MainActor in self?.mics = Devices.microphones } }
        let c = NSWorkspace.shared.notificationCenter
        c.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.willSleep() } }
        c.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.didWake() } }
    }

    private var awake: NSObjectProtocol?    // keeps the Mac from sleeping by itself, from the start until the last word is written
    private var slept: Date?
    private var ending: [() -> Void] = []
    private var lastCheck = 0.0

    /// The meeting's clock stands still while the Mac sleeps, so both channels stay in step.
    func willSleep() {
        guard state == .recording else { return }
        Log.write("sleep while recording")
        slept = Date(); save(); channels.forEach { $0.sync() }
    }

    func didWake() {
        guard state == .recording, let s = slept else { return }
        slept = nil
        let sec = Date().timeIntervalSince(s)
        Log.write("woke after \(Int(sec)) s")
        let gap = sec < 90 ? L("\(Int(sec)) giây") : L("\(Int((sec / 60).rounded())) phút")
        notes += (notes.isEmpty || notes.hasSuffix("\n") ? "" : "\n") + L("- [\(clock(elapsed))] Máy ngủ \(gap), đoạn này không được ghi.\n")
        save()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.mic?.wake(); self.system?.wake() }
    }

    @Published var summary: Summary?
    @Published var summarizing = false
    @Published var translating = false
    @Published var askConsent = false
    /// Changing it turns translation off, so that nothing goes to Claude without being asked for.
    @Published var translator = Translator(rawValue: UserDefaults.standard.string(forKey: "translator") ?? "") ?? .claude {
        didSet { UserDefaults.standard.set(translator.rawValue, forKey: "translator"); if translator != oldValue { translateTo = nil } }
    }
    let apple = AppleTranslate()
    /// Off at every launch: with Claude, translation sends text for as long as it is on.
    @Published var translateTo: Lang? { didSet {
        guard translateTo != oldValue else { return }
        guard translateTo != nil else { return }     // off keeps what is already translated
        if message == translationError { message = nil }
        declined = []
        for i in lines.indices { lines[i].translation = nil }
        dirty = true
        if translator == .apple { pump() } else { withConsent { self.pump() } }
    } }
    private var translationError: String?
    private var declined: Set<Lang> = []     // the user did not let macOS download these: their lines stay as they are
    private var afterConsent: (() -> Void)?
    private var lastBatch = 0.0
    private var generation = 0      // answers for an earlier meeting are dropped

    private(set) var file: MeetingFile?
    private(set) var channels: [Channel] = []
    private var mic: MicCapture?
    private var system: SystemCapture?
    private var echo: EchoCanceller?
    private var micHeard = 0.0      // when the raw microphone last gave anything but silence
    private var t0 = 0.0
    private var timer: Timer?
    private var dirty = false
    private var settling = false
    private var known: String?      // the note as last written, see MeetingFile.writeNote
    let library = Library()
    let player = Player()
    private var lastSave = 0.0

    var busy: Bool { state != .idle }
    /// Quitting has to wait: a recording is running or its last words are being written.
    /// Runs `then` once nothing is being recorded, restored or written.
    func whenIdle(_ then: @escaping () -> Void) { if state == .idle { then() } else { ending.append(then) } }
    var holdsRecording: Bool { !channels.isEmpty && (state == .recording || state == .finishing) }

    func start() {
        guard state == .idle, mayLeave() else { return }
        if file != nil { newMeeting() }     // the one on screen is finished: its title and notes are its own
        player.stop()
        state = .starting; message = nil; warning = nil
        AVCaptureDevice.requestAccess(for: .audio) { ok in Task { @MainActor in self.begin(micAllowed: ok) } }
    }

    private func recognizer(_ speaker: String) -> (Lang, Double) throws -> Listener {
        let glossary = UserDefaults.standard.string(forKey: "glossary") ?? ""
        return { lang, offset in
            try makeListener(speaker: speaker, lang: lang, glossary: glossary, offset: offset,
                           onLine: { l in Task { @MainActor in self.add(l) } },
                           onPartial: { s, t in Task { @MainActor in self.partial[s] = t } })
        }
    }

    static let noMicPermission = L("Chưa có quyền micro (Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Micro, bật MeetingNote)")
    static var filtersEcho: Bool { UserDefaults.standard.object(forKey: "filterEcho") as? Bool ?? true }

    private func add(_ l: Line) {
        // what the echo filter let through comes back as a second copy under the user's name
        if Self.filtersEcho, system != nil || state == .finishing {
            let others = lines.filter { $0.speaker == "Người khác" }
            if l.speaker == "Tôi", isEcho(l, of: others) { return }
            if l.speaker == "Người khác" { lines.removeAll { $0.speaker == "Tôi" && $0.end > l.start - 30 && isEcho($0, of: others + [l]) } }
        }
        // the two sources are not transcribed at the same pace
        lines.insert(l, at: (lines.lastIndex { $0.start <= l.start } ?? -1) + 1); dirty = true
    }

    func begin(micAllowed: Bool) {
        do {
            let keep = UserDefaults.standard.object(forKey: "keepAudio") as? Bool ?? true
            lines = []; partial = [:]; elapsed = 0; summary = nil; generation += 1
            let f = try MeetingFile(title: title)
            file = f; known = nil
            t0 = now()
            let me = try Channel(speaker: "Tôi", t0: t0, lang: lang, audio: keep ? f.folder.appendingPathComponent("toi.m4a") : nil, make: recognizer("Tôi"))
            let others = try Channel(speaker: "Người khác", t0: t0, lang: lang, audio: keep ? f.folder.appendingPathComponent("nguoi-khac.m4a") : nil, make: recognizer("Người khác"))
            channels = [me, others]
            for c in channels {
                c.onError = { e in
                    Log.write("audio file: \(Log.code(e))")
                    Task { @MainActor in self.message = L("Không ghi được file âm thanh (\(e.localizedDescription)). Lời thoại vẫn đang được chép.") }
                }
            }
            awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Recording a meeting")
            slept = nil; lastSave = 0; lastCheck = 0; lowDisk = false
            let m = makeMic(), s = makeSystem()
            let e = Self.filtersEcho ? EchoCanceller(t0: t0) { me.push($0, $1) } : nil
            echo = e; micHeard = t0; m.uid = micUID
            m.onAudio = { pcm, at in
                if let e { e.microphone(pcm, at) } else { me.push(pcm, at) }
                if pcm.contains(where: { abs($0) > 1e-4 }) { Task { @MainActor in self.micHeard = at } }
            }
            s.onAudio = { e?.speakers($0, $1); others.push($0, $1) }
            m.onError = { e in Task { @MainActor in self.message = e } }
            s.onError = { e in Task { @MainActor in self.message = e } }
            m.onStarted = { Task { @MainActor in self.message = nil } }
            // either one alone is still useful: a meeting in a room, or one only listened to
            var micError: String?
            if micAllowed {
                do { try m.start() } catch { micError = error.localizedDescription }
                mic = m
            } else { micError = Self.noMicPermission }
            system = s
            s.start { error in Task { @MainActor in
                guard let error, self.system === s else { return }
                self.system = nil
                if let micError { self.stop(); self.message = micError + ". " + error.localizedDescription }
                else { self.message = error.localizedDescription + L(". Vẫn đang ghi micro.") }
            } }
            let failed = micError
            if let failed { message = failed + L(". Chỉ đang ghi âm thanh máy.") }
            state = .recording
            Log.write("recording: mic \(failed == nil), language \(lang.rawValue), echo filter \(e != nil), audio kept \(keep)")
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in Task { @MainActor in self.tick() } }
            save()
        } catch {
            Log.write("could not start: \(Log.code(error))")
            stopCapture(); channels = []; state = .idle; letSleep()
            message = error.localizedDescription
        }
    }

    private func letSleep() { if let awake { ProcessInfo.processInfo.endActivity(awake) }; awake = nil }

    private var lowDisk = false
    private func checkDisk() {
        guard let file, let free = try? file.folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage else { return }
        lowDisk = free < 300_000_000
    }

    private func tick() {
        guard state == .recording else { return }
        elapsed = now() - t0
        for c in channels { levels[c.speaker] = c.level }
        let now = t0 + elapsed, others = channels.last
        if elapsed - lastCheck > 5 || lastCheck == 0 { lastCheck = elapsed; checkDisk(); mic?.revive(); system?.revive() }
        if lowDisk { warning = L("Ổ đĩa sắp đầy (còn dưới 300 MB). Hãy giải phóng dung lượng để không mất phần ghi tiếp theo.") }
        else if mic != nil, now - micHeard > 15 {
            warning = L("Micro im lặng \(Int(now - micHeard)) giây. Kiểm tra micro có bị tắt tiếng không, hoặc chọn micro khác.")
        } else if let others, system != nil, others.peak > 0, now - others.heard > 180 {
            warning = L("Đã \(Int((now - others.heard) / 60)) phút không có âm thanh máy. Nếu người khác đang nói, kiểm tra loa hoặc tai nghe đang chọn.")
        } else { warning = elapsed > 20 && system != nil && others?.peak == 0
            ? L("Chưa nghe thấy âm thanh máy. Nếu người khác đang nói, hãy cấp quyền Ghi âm thanh hệ thống cho MeetingNote rồi mở lại app.") : nil }
        if dirty, elapsed - lastSave > 2 { save() }
        pump()
    }

    @discardableResult
    func save() -> Bool {
        guard let file else { return true }
        dirty = false; lastSave = elapsed
        let s = MeetingFile.markdown(title: title, started: file.started, duration: elapsed, notes: notes, lines: lines, summary: summary)
        do {
            if !channels.isEmpty { try file.write(.init(title: title, notes: notes, lang: lang, started: file.started, elapsed: elapsed, lines: lines)) }
            try file.writeNote(s, known: &known)
            if channels.isEmpty, state != .finishing || recovering || settling {
                try JSONEncoder().encode(Record(title: title, notes: notes, lang: lang, started: file.started, elapsed: elapsed, lines: lines, summary: summary, note: known)).write(to: file.record, options: .atomic)
                library.refresh()
            }
            return true
        } catch {
            Log.write("save: \(Log.code(error))")
            message = L("Không lưu được: \(error.localizedDescription)"); dirty = true
            return false
        }
    }

    private func stopCapture() {
        mic?.stop(); system?.stop(); echo?.flush(); mic = nil; system = nil; echo = nil
        timer?.invalidate(); timer = nil
    }

    func stop(then: (() -> Void)? = nil) {
        if state == .finishing, let then { ending.append(then) }
        guard state == .recording else { if state == .idle { then?() }; return }
        if let then { ending.append(then) }
        state = .finishing; warning = nil
        elapsed = now() - t0
        stopCapture()
        let g = DispatchGroup()
        for c in channels { g.enter(); c.finish { g.leave() } }
        // notify runs after the lines queued before it on the main actor
        g.notify(queue: .main) { Task { @MainActor in
            self.channels = []; self.levels = [:]; self.partial = [:]
            self.settle()
            Log.write("recorded \(Int(self.elapsed)) s, \(self.lines.count) lines")
            self.finished(); self.meetingEnded()
        } }
    }

    /// The note of a finished recording is only in memory: a full disk, or one that was taken away.
    private(set) var unsaved = false

    /// Writes the finished meeting and clears what only a recording needs. False while the disk refuses it: the draft and the
    /// bare audio then stay, and this is tried again.
    @discardableResult
    func settle() -> Bool {
        settling = true; defer { settling = false }
        guard let f = file, save() else {
            if file != nil {
                unsaved = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { if self.unsaved, self.state == .idle { self.settle() } }
            }
            return file == nil
        }
        if unsaved {
            message = nil
            for n in ["toi.aac", "nguoi-khac.aac"] {
                let raw = f.folder.appendingPathComponent(n)
                if FileManager.default.fileExists(atPath: raw.path) { DispatchQueue.global().async { _ = try? AudioWriter.finalize(raw) } }
            }
        }
        unsaved = false
        try? FileManager.default.removeItem(at: f.draft)
        library.refresh()
        return true
    }

    /// Before anything that would put this meeting out of memory.
    private func mayLeave() -> Bool {
        if !unsaved || settle() { return true }
        message = L("Cuộc họp vừa ghi chưa lưu được vì ổ đĩa đầy hoặc không ghi được. Hãy giải phóng dung lượng rồi thử lại.")
        return false
    }

    private func finished() {
        state = .idle; letSleep()
        let run = ending; ending = []
        // after the caller is done too: one of these may quit the app
        DispatchQueue.main.async { run.forEach { $0() } }
    }

    // MARK: interrupted meetings

    /// Puts together what an earlier run could not finish: closes the audio, and writes down what had been said but not yet
    /// transcribed. The latest one is left open in the window.
    func recover() {
        guard state == .idle else { return }
        let found = MeetingFile.interrupted()
        guard !found.isEmpty else { return }
        state = .finishing; recovering = true
        Log.write("recovering \(found.count)")
        Task { @MainActor in
            for (f, d) in found { await self.restore(f, d) }
            self.message = found.count == 1 ? L("Cuộc họp trước bị gián đoạn giữa chừng, đã được khôi phục.") : L("\(found.count) cuộc họp bị gián đoạn đã được khôi phục, đang mở cuộc mới nhất.")
            self.recovering = false; self.finished(); self.library.refresh()
        }
    }

    private func restore(_ f: MeetingFile, _ draft: MeetingFile.Draft) async {
        var d = draft
        d.attempts += 1
        try? f.write(d)     // so that a meeting that cannot be read never stops the app from opening again
        file = nil          // nothing is saved for it until its own title and notes are in place
        title = d.title; notes = d.notes; lines = d.lines; elapsed = d.elapsed; summary = nil; generation += 1
        file = f; known = nil
        for (speaker, name) in [("Tôi", "toi"), ("Người khác", "nguoi-khac")] where d.attempts <= 2 {
            let raw = f.folder.appendingPathComponent(name + ".aac"), done = f.folder.appendingPathComponent(name + ".m4a")
            let last = lines.filter { $0.speaker == speaker }.map(\.end).max() ?? 0
            let glossary = UserDefaults.standard.string(forKey: "glossary") ?? "", lang = d.lang, was = d.elapsed
            let r = await Task.detached(priority: .userInitiated) { () -> ([Line], Double) in
                let u = (try? AudioWriter.finalize(raw)) ?? (FileManager.default.fileExists(atPath: raw.path) ? raw : done)
                guard FileManager.default.fileExists(atPath: u.path) else { return ([], 0) }
                var got: [Line] = [], n = 0
                // the last words were at most this far behind; silence before that has nothing to add
                let from = max(0, last, was - 120)
                do {
                    let rec = try makeListener(speaker: speaker, lang: lang, glossary: glossary, offset: from, onLine: { got.append($0) }, onPartial: { _, _ in })
                    try readAudio(u, from: from) { rec.push($0); n += $0.count; rec.waitUntilIdle() }
                    rec.finish {}; rec.waitUntilIdle()
                } catch { Log.write("recover \(name): \(Log.code(error))") }
                return (got, n == 0 ? 0 : from + Double(n) / 16000)
            }.value
            r.0.forEach(add)
            elapsed = max(elapsed, r.1)
        }
        if save() { try? FileManager.default.removeItem(at: f.draft) }
        Log.write("recovered \(Int(elapsed)) s, \(lines.count - d.lines.count) more lines")
    }

    private func meetingEnded() {
        pump()
        if UserDefaults.standard.bool(forKey: "autoSummary"), !lines.isEmpty { summarize() }
    }

    // MARK: summary and translation

    private var consented: Bool { UserDefaults.standard.bool(forKey: "claudeConsent") }

    private func withConsent(_ run: @escaping () -> Void) {
        if consented { run() } else { afterConsent = run; askConsent = true }
    }

    func answerConsent(_ yes: Bool) {
        let run = afterConsent; afterConsent = nil
        if yes { UserDefaults.standard.set(true, forKey: "claudeConsent"); run?() } else { translateTo = nil }
    }

    func summarize() {
        guard state == .idle, !summarizing, !lines.isEmpty || !notes.isEmpty else { return }
        withConsent {
            self.summarizing = true; self.message = nil
            let (t, n, ls, g) = (self.title, self.notes, self.lines, self.generation)
            let to = Lang(rawValue: UserDefaults.standard.string(forKey: "summaryLang") ?? "") ?? .vi
            DispatchQueue.global(qos: .userInitiated).async {
                let r = Result { try Claude.summarize(title: t, notes: n, lines: ls, in: to) }
                Task { @MainActor in
                    self.summarizing = false
                    guard g == self.generation else { return }
                    switch r {
                    case .success(let s): self.summary = s; self.save()
                    case .failure(let e): self.message = e.localizedDescription
                    }
                }
            }
        }
    }

    /// Translates the lines still without a translation, a batch at a time.
    private func pump() {
        let by = translator
        guard let to = translateTo, by == .apple || consented, !translating else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // while recording, wait a little so that lines go together
        if state == .recording, now - lastBatch < (by == .apple ? 1 : 5) { return }
        var todo = lines.filter { $0.translation == nil && $0.lang != to.rawValue }, from = to
        if by == .apple {
            let langs = todo.map(AppleTranslate.source)
            // already in that language, or not to be translated: keeps its own text
            let stays = declined.union([to])
            let same = Set(zip(todo, langs).filter { stays.contains($1) }.map(\.0.id))
            for i in lines.indices where same.contains(lines[i].id) { lines[i].translation = lines[i].text; dirty = true }
            from = langs.first { !stays.contains($0) } ?? to
            todo = zip(todo, langs).filter { $1 == from && $1 != to }.map(\.0)
        }
        todo = Array(todo.prefix(40))
        guard !todo.isEmpty else { return }
        translating = true; lastBatch = now
        let g = generation
        let done: @MainActor (Result<[Int: String], Error>) -> Void = { r in
            self.translating = false
            guard g == self.generation, self.translateTo == to, self.translator == by else { self.pump(); return }
            switch r {
            case .success(let t):
                for (i, l) in todo.enumerated() {
                    // a line left out keeps its own text, so it is not sent again and again; one corrected meanwhile waits its turn
                    if let k = self.lines.firstIndex(where: { $0.id == l.id && $0.text == l.text }) { self.lines[k].translation = t[i] ?? l.text }
                }
                self.dirty = true
                if self.state != .recording { self.save() }
                self.pump()
            case .failure(is AppleTranslate.NoLanguage):
                self.declined.insert(from)
                self.translationError = L("Chưa có gói ngôn ngữ để dịch từ \(from.label) sang \(to.label), nên các câu đó giữ nguyên. Nếu macOS đang tải, hãy đợi tải xong rồi tắt và bật lại Dịch.")
                self.message = self.translationError
                self.pump()
            case .failure(let e):
                self.translateTo = nil
                self.translationError = e.localizedDescription + L(" Đã tắt dịch.")
                self.message = self.translationError
            }
        }
        if by == .apple { apple.translate(todo.map(\.text), from: from, to: to, done: done); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Result { try Claude.translate(todo.map(\.text), to: to) }
            Task { @MainActor in done(r) }
        }
    }

    func toggle() { if state == .recording { stop() } else { start() } }

    /// What is on screen, for exporting. Nil while there is nothing.
    var current: Record? {
        guard let file else { return nil }
        return Record(title: title, notes: notes, lang: lang, started: file.started, elapsed: elapsed, lines: lines, summary: summary)
    }

    func newMeeting() {
        guard state == .idle, mayLeave() else { return }
        if dirty, file != nil { save() }
        file = nil; lines = []; notes = ""; title = ""; elapsed = 0; message = nil; summary = nil; generation += 1; known = nil
        dirty = false
        player.stop()
    }

    // MARK: saved meetings

    /// Shows a finished meeting again. Nothing is written until something in it is changed.
    func open(_ folder: URL) {
        guard state == .idle, folder != file?.folder, mayLeave() else { return }
        guard let r = MeetingFile.read(folder) else { message = L("Không đọc được cuộc họp này."); return }
        newMeeting()
        translateTo = nil       // before the lines are in: changing it clears their translations
        title = r.title == "Cuộc họp" ? "" : r.title; notes = r.notes; lines = r.lines; elapsed = r.elapsed; summary = r.summary; known = r.note
        file = MeetingFile(folder: folder, started: r.started)
        dirty = false
    }

    /// To the Trash, where it can be taken back from.
    func delete(_ folder: URL) {
        let mine = file?.folder == folder
        guard state == .idle || !mine else { return }
        if mine { dirty = false; unsaved = false; newMeeting() }
        do { try FileManager.default.trashItem(at: folder, resultingItemURL: nil) } catch { message = L("Không xoá được: \(error.localizedDescription)") }
        library.refresh()
    }

    func edit(_ id: UUID, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard state == .idle, let i = lines.firstIndex(where: { $0.id == id }), lines[i].text != t else { return }
        if t.isEmpty { lines.remove(at: i) } else { lines[i].text = t; lines[i].translation = nil }
        dirty = true; save()
    }

    /// One line, or every line of the same speaker.
    func rename(_ id: UUID, to name: String, all: Bool) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard state == .idle, !n.isEmpty, let l = lines.first(where: { $0.id == id }) else { return }
        for i in lines.indices where all ? lines[i].speaker == l.speaker : lines[i].id == id { lines[i].speaker = n }
        dirty = true; save()
    }

    /// Changes typed while nothing is being recorded, a moment after the last key.
    func saveEdits() {
        editing?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.saveNow() }
        editing = w; DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: w)
    }
    func saveNow() { if state == .idle, dirty, file != nil { save() } }
    private var editing: DispatchWorkItem?

    func mark(_ kind: String) {
        notes += (notes.isEmpty || notes.hasSuffix("\n") ? "" : "\n") + "- [\(clock(elapsed))] \(kind): "
    }

    func importFile(_ url: URL) {
        guard state == .idle, mayLeave() else { return }
        if file != nil { newMeeting() }
        state = .finishing; message = nil; lines = []; elapsed = 0; summary = nil; generation += 1
        if title.isEmpty { title = url.deletingPathExtension().lastPathComponent }
        do {
            file = try MeetingFile(title: title)
            let rec = try recognizer("Ghi âm")(lang, 0)
            Task.detached {
                var err: String?, n = 0
                do {
                    try readAudio(url) { pcm in
                        rec.push(pcm); n += pcm.count
                        rec.waitUntilIdle() // no faster than the model, so memory stays flat
                        let at = Double(n) / 16000
                        Task { @MainActor in self.elapsed = at }
                    }
                } catch { err = error.localizedDescription }
                let e = err
                rec.finish { Task { @MainActor in
                    if let e { self.message = e }
                    self.partial = [:]; self.settle(); self.finished(); self.meetingEnded()
                } }
            }
        } catch { message = error.localizedDescription; state = .idle }
    }
}
