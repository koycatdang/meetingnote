import AVFoundation
import SwiftUI

struct Meter: View {
    let name: String, level: Float
    var body: some View {
        HStack(spacing: 6) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            ProgressView(value: Double(min(1, level.squareRoot()))).frame(width: 60)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Âm lượng \(name)")
    }
}

struct ContentView: View {
    @ObservedObject var m: Model
    @State private var importing = false
    @AppStorage("welcomed") private var welcomed = false

    var body: some View {
        NavigationSplitView {
            Sidebar(m: m, library: m.library).navigationSplitViewColumnWidth(min: 190, ideal: 230, max: 340)
        } detail: { meeting }
        .toolbar {
            ToolbarItem(placement: .navigation) { SettingsLink { Label("Cài đặt", systemImage: "gearshape") }.help("Cài đặt") }
            ToolbarItem { Button { m.newMeeting() } label: { Label("Cuộc họp mới", systemImage: "square.and.pencil") }.help("Cuộc họp mới").disabled(m.busy) }
            ToolbarItem {
                Menu {
                    ForEach(Export.Kind.allCases, id: \.self) { k in
                        Button("Xuất ra \(k.name)…") { if let r = m.current { do { try Export.save(r, k) } catch { m.message = L("Không xuất được: \(error.localizedDescription)") } } }
                    }
                    Button("Chép tóm tắt và ghi chú") { if let r = m.current { Export.copy(r) } }
                    Divider()
                    Button("Hiện trong Finder") { if let f = m.file { m.save(); NSWorkspace.shared.activateFileViewerSelecting([f.note]) } }
                } label: { Label("Xuất", systemImage: "square.and.arrow.up") }.help("Xuất hoặc chia sẻ").disabled(m.current == nil || m.busy)
            }
        }
        // the system draws the toolbar's own background a few points left of the sidebar's edge, which shows as a step
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .frame(minWidth: 960, minHeight: 480)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .mpeg4Movie]) { if case .success(let u) = $0 { m.importFile(u) } }
        .sheet(isPresented: $m.checking) { CheckView(m: m) }
        .sheet(isPresented: Binding(get: { !welcomed && !m.busy }, set: { _ in })) { Welcome(m: m) }
        .alert("Gửi nội dung họp cho Claude?", isPresented: $m.askConsent) {
            Button("Đồng ý") { m.answerConsent(true) }
            Button("Không", role: .cancel) { m.answerConsent(false) }
        } message: {
            Text("Tóm tắt và dịch gửi lời thoại, ghi chú và tên cuộc họp tới Anthropic qua Claude Code trên máy này, và tính vào hạn mức gói Claude của bạn. File ghi âm không được gửi. Chép lời vẫn chạy hoàn toàn trên máy.")
        }
        .onChange(of: m.notes) { m.saveEdits() }
        .onChange(of: m.title) { m.saveEdits() }
        .onAppear { m.library.refresh() }
        .appleTranslation(m.apple)
    }

    private var meeting: some View {
        VStack(spacing: 0) {
            UpdateBar(busy: m.busy)
            HStack(spacing: 12) {
                TextField("Tên cuộc họp", text: $m.title).textFieldStyle(.roundedBorder).disabled(m.busy).onSubmit { m.saveNow() }
                Picker("Ngôn ngữ", selection: $m.lang) { ForEach(Lang.allCases) { Text($0.label).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 300)
                    .disabled(m.state == .starting || m.state == .finishing)
                switch m.state {
                case .idle:
                    Button { m.start() } label: { Label("Ghi", systemImage: "record.circle") }.buttonStyle(.borderedProminent).tint(.red).keyboardShortcut("r")
                        .help(m.file == nil ? L("Bắt đầu ghi") : L("Ghi một cuộc họp mới"))
                case .recording:
                    Button { m.stop() } label: { Label("Dừng", systemImage: "stop.fill") }.buttonStyle(.borderedProminent).keyboardShortcut("r")
                case .starting, .finishing:
                    ProgressView().controlSize(.small)
                }
            }.padding(12)
            HStack(spacing: 12) {
                MicPicker(m: m).frame(maxWidth: 320)
                if m.state == .recording { Meter(name: L("Tôi"), level: m.levels["Tôi"] ?? 0); Meter(name: L("Người khác"), level: m.levels["Người khác"] ?? 0) }
                Spacer()
                Button("Kiểm tra âm thanh…") { m.checking = true }.disabled(m.busy)
            }.padding(.horizontal, 12).padding(.bottom, 10)
            if let t = m.message ?? m.warning {
                Label(t, systemImage: "exclamationmark.triangle").font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 8).background(.yellow.opacity(0.18))
            }
            Divider()
            HSplitView {
                transcript.frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Ghi chú").font(.headline)
                        Spacer()
                        Button("Quyết định") { m.mark(L("Quyết định")) }
                        Button("Việc cần làm") { m.mark(L("Việc cần làm")) }
                    }
                    TextEditor(text: $m.notes).font(.body).accessibilityLabel("Ghi chú")
                    Divider()
                    HStack {
                        Text("Tóm tắt").font(.headline)
                        Spacer()
                        if m.summarizing { ProgressView().controlSize(.small) }
                        Button(m.summary == nil ? L("Tóm tắt bằng Claude") : L("Tóm tắt lại")) { m.summarize() }
                            .disabled(m.busy || m.summarizing || (m.lines.isEmpty && m.notes.isEmpty))
                    }
                    if let s = m.summary { ScrollView { SummaryView(s: s) }.frame(maxHeight: .infinity) }
                }.padding(12).frame(minWidth: 280, maxHeight: .infinity)
            }
            Divider()
            HStack(spacing: 14) {
                if m.state == .idle, !audio.isEmpty { PlayerBar(player: m.player, audio: audio) }
                Text(clock(m.elapsed)).monospacedDigit().accessibilityLabel("Thời lượng \(clock(m.elapsed))")
                if m.state == .finishing { Text(m.recovering ? L("Đang khôi phục cuộc họp bị gián đoạn…") : L("Đang chép nốt…")).foregroundStyle(.secondary) }
                Spacer()
                if m.translating { ProgressView().controlSize(.small) }
                Picker("Dịch", selection: $m.translateTo) {
                    Text("Tắt").tag(Lang?.none)
                    ForEach(Lang.spoken) { Text($0.label).tag(Lang?.some($0)) }
                }.frame(width: 170)     // fixedSize sometimes measured it before its text was there
                Button("Chép từ file…") { importing = true }.disabled(m.busy)
            }.padding(10)
        }
    }

    private var audio: [URL] { m.busy ? [] : m.file?.audio ?? [] }

    private var transcript: some View {
        ScrollViewReader { p in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if m.lines.isEmpty && !m.busy {
                        Text("Chọn ngôn ngữ rồi bấm Ghi. Đeo tai nghe cho kết quả tốt nhất; nếu dùng loa ngoài, app sẽ lọc tiếng loa khỏi micro.").foregroundStyle(.secondary)
                    }
                    if m.lines.isEmpty, m.state == .recording {
                        Text("Đang nghe. Nhớ báo cho mọi người biết bạn đang ghi cuộc họp.").foregroundStyle(.secondary)
                    }
                    let audio = audio
                    ForEach(Array(m.lines.enumerated()), id: \.element.id) { i, l in
                        LineView(m: m, player: m.player, l: l, audio: audio, next: i + 1 < m.lines.count ? m.lines[i + 1].start : .infinity)
                    }
                    ForEach(m.partial.keys.sorted(), id: \.self) { k in
                        if let t = m.partial[k], !t.isEmpty { Text(t).foregroundStyle(.secondary).italic() }
                    }
                    Color.clear.frame(height: 1).id("end")
                }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: m.lines.count) { if m.busy { p.scrollTo("end") } }
            .onChange(of: m.file?.folder) { if !m.busy, let f = m.lines.first { p.scrollTo(f.id, anchor: .top) } }
        }
    }
}

struct MicPicker: View {
    @ObservedObject var m: Model
    var body: some View {
        Picker("Micro", selection: $m.micUID) {
            Text(Devices.defaultInput.map { L("Theo hệ thống (\($0.name))") } ?? L("Theo hệ thống (không có micro)")).tag("")
            ForEach(m.mics) { Text($0.name).tag($0.id) }
            if !m.micUID.isEmpty, !m.mics.contains(where: { $0.id == m.micUID }) { Text("Micro đã chọn (chưa cắm)").tag(m.micUID) }
        }.disabled(m.state == .starting || m.state == .finishing)
    }
}

/// Listens to both sources without recording or keeping anything.
@MainActor
final class SoundCheck: ObservableObject {
    @Published var mic: Float = 0
    @Published var system: Float = 0
    @Published var micOK = false
    @Published var systemOK = false
    @Published var error: String?
    @Published var played = false
    private let m = MicCapture(), s = SystemCapture()
    private var closed = false
    private var sound: NSSound?

    @Published var waiting = false
    @Published var systemReady = false

    func start(_ uid: String) {
        // the system's sound does not wait for the answer about the microphone
        s.onAudio = { pcm, _ in let l = pcm.reduce(0) { max($0, abs($1)) }; Task { @MainActor in self.system = max(l, self.system * 0.8); if l > 0.001 { self.systemOK = true } } }
        s.onError = { e in Task { @MainActor in self.error = e } }
        s.start { e in Task { @MainActor in if let e { self.error = e.localizedDescription } else { self.systemReady = true } } }
        waiting = AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined
        AVCaptureDevice.requestAccess(for: .audio) { ok in Task { @MainActor in
            self.waiting = false
            guard !self.closed else { return }
            self.m.uid = uid
            self.m.onAudio = { pcm, _ in let l = pcm.reduce(0) { max($0, abs($1)) }; Task { @MainActor in self.mic = l; if l > 0.02 { self.micOK = true } } }
            self.m.onStarted = { Task { @MainActor in self.error = nil } }
            self.m.onError = { e in Task { @MainActor in self.error = e } }
            if ok { do { try self.m.start() } catch { self.error = error.localizedDescription } }
            else { self.error = Model.noMicPermission + "." }
        } }
    }
    func use(_ uid: String) { micOK = false; mic = 0; error = nil; m.uid = uid }
    func play() { played = true; sound = NSSound(named: "Glass"); sound?.play() }
    func stop() { guard !closed else { return }; closed = true; m.stop(); s.stop() }
}

/// Both meters, the microphone's choice and the test sound.
struct SoundRows: View {
    @ObservedObject var m: Model
    @StateObject private var c = SoundCheck()
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            MicPicker(m: m)
            row(L("Tôi"), c.mic, c.micOK, c.micOK ? L("Micro nghe rõ.") : c.waiting ? L("Đang chờ bạn cho phép dùng micro trong hộp thoại của macOS.") : L("Nói thử một câu với âm lượng như khi họp."))
            row(L("Người khác"), c.system, c.systemOK, c.systemOK ? L("App bắt được âm thanh máy.")
                : !c.systemReady ? L("Đang chờ bạn cho phép ghi âm thanh hệ thống trong hộp thoại của macOS.")
                : c.played ? L("Chưa bắt được. Kiểm tra âm lượng máy và quyền Ghi âm thanh hệ thống của MeetingNote.") : L("Bấm Phát tiếng thử."))
            HStack {
                Button("Phát tiếng thử") { c.play() }.disabled(!c.systemReady)
                Text("Phát ra: \(Devices.defaultOutput?.name ?? "?")").foregroundStyle(.secondary).lineLimit(1)
            }
            if Devices.builtInSpeakers {
                Text(Model.filtersEcho ? L("Đang dùng loa ngoài: app sẽ lọc tiếng loa khỏi micro. Tai nghe vẫn cho kết quả tốt hơn.")
                     : L("Đang dùng loa ngoài nhưng lọc tiếng loa đang tắt trong Cài đặt.")).font(.callout).foregroundStyle(.secondary)
            }
            if let e = c.error { Label(e, systemImage: "exclamationmark.triangle").font(.callout) }
            Text("Khi kiểm tra, app không ghi và không lưu gì.").font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { c.start(m.micUID) }.onDisappear { c.stop() }
        .onChange(of: m.micUID) { c.use(m.micUID) }
        .onChange(of: m.state) { if m.busy { c.stop() } }
    }
    private func row(_ name: String, _ level: Float, _ ok: Bool, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dotted").foregroundStyle(ok ? .green : .secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text(name).bold().frame(width: 90, alignment: .leading); ProgressView(value: Double(min(1, level.squareRoot()))).accessibilityHidden(true) }
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

struct CheckView: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Kiểm tra âm thanh").font(.title3.bold())
            SoundRows(m: m)
            HStack {
                Spacer()
                Button("Đóng") { m.checking = false }.keyboardShortcut(.cancelAction)
                Button("Ghi") { m.checking = false; m.start() }.keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 460)
    }
}

struct SummaryView: View {
    let s: Summary
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(s.overview)
            part(Heading.decisions, s.decisions)
            part(Heading.actions, s.actions.map(\.line))
            part(L("Câu hỏi còn mở"), s.questions)
        }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func part(_ t: String, _ xs: [String]) -> some View {
        if !xs.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(.subheadline.bold())
                ForEach(Array(xs.enumerated()), id: \.offset) { Text("• " + $0.element) }
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var m: Model
    @AppStorage("filterEcho") private var filterEcho = true
    @AppStorage("autoSummary") private var autoSummary = false
    @AppStorage("summaryLang") private var summaryLang = "vi"
    @AppStorage("claudeModel") private var claudeModel = ""
    @AppStorage("glossary") private var glossary = ""
    @AppStorage("keepAudio") private var keepAudio = true
    @AppStorage("watchCalls") private var watchCalls = true
    @AppStorage("hotKey") private var hotKey = false
    @ObservedObject private var updates = Updater.shared
    var body: some View {
        Form {
            Toggle("Giữ file ghi âm cùng biên bản", isOn: $keepAudio)
            Toggle("Lọc tiếng loa khỏi micro", isOn: $filterEcho)
            Toggle("Nhắc ghi khi một app họp bắt đầu dùng micro", isOn: $watchCalls)
            Toggle("Bắt đầu và dừng ghi bằng ⌃⌥R từ mọi app", isOn: $hotKey).onChange(of: hotKey) { HotKey.update() }
            if updates.available { Toggle("Tự kiểm tra bản mới", isOn: $updates.automatic) }
            Toggle("Tự tóm tắt bằng Claude khi dừng ghi", isOn: $autoSummary)
            Picker("Ngôn ngữ tóm tắt", selection: $summaryLang) { ForEach(Lang.spoken) { Text($0.label).tag($0.rawValue) } }
            Picker("Model Claude", selection: $claudeModel) {
                Text("Mặc định của Claude Code").tag("")
                Text("Opus").tag("opus"); Text("Sonnet").tag("sonnet"); Text("Haiku (nhẹ nhất)").tag("haiku")
            }
            Picker("Dịch bằng", selection: $m.translator) {
                Text("Claude").tag(Translator.claude)
                Text("macOS (chạy trên máy)").tag(Translator.apple)
            }
            if m.translator == .apple {
                Text("Không cần Claude, lời thoại không rời khỏi máy. Lần đầu, macOS sẽ hỏi để tải gói ngôn ngữ.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text("Thuật ngữ và tên riêng, mỗi dòng một mục:")
            TextEditor(text: $glossary).font(.body).frame(height: 220)
            Text("Áp dụng từ lần ghi kế tiếp.").font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(width: 440)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static let model = Model()
    @MainActor private static let calls = CallWatch(model)
    @MainActor func applicationDidFinishLaunching(_ n: Notification) {
        Log.write("launched \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?"), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        Support.askToInstall()
        Self.model.recover()
        Updater.shared.start()
        Support.askAfterCrash()
        HotKey.update()
        Self.calls.start()
    }
    // it stays in the menu bar
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }
    @MainActor private func leave() -> Bool {
        if !Self.model.unsaved || Self.model.settle() { return true }
        let q = NSAlert()
        q.messageText = L("Cuộc họp vừa ghi chưa lưu được")
        q.informativeText = L("Ổ đĩa đầy hoặc không ghi được. Nếu thoát bây giờ, phần lời thoại chưa lưu sẽ mất.")
        q.addButton(withTitle: L("Quay lại")); q.addButton(withTitle: L("Vẫn thoát"))
        return q.runModal() == .alertSecondButtonReturn
    }
    // quitting while recording first writes out the last words
    @MainActor func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        Self.model.saveNow()
        guard Self.model.holdsRecording else { return leave() ? .terminateNow : .terminateCancel }
        Self.model.stop { DispatchQueue.main.async { a.reply(toApplicationShouldTerminate: self.leave()) } }
        return .terminateLater
    }
}

struct MeetingNoteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("MeetingNote", id: "main") { ContentView(m: AppDelegate.model) }.defaultSize(width: 1160, height: 680)
            .commands {
                CommandGroup(replacing: .appInfo) { AboutButton() }
                CommandGroup(after: .appInfo) { Button("Kiểm tra bản cập nhật…") { Updater.shared.check() }.disabled(!Updater.shared.available) }
                CommandGroup(replacing: .help) {
                    Button("Báo lỗi…") { Support.report() }
                    Button("Mở nhật ký lỗi") { NSWorkspace.shared.open(Log.folder) }
                    Divider()
                    Button("Giấy phép phần mềm") { Support.licenses() }
                }
            }
        Window(L("Giới thiệu về MeetingNote"), id: "about") { AboutView() }.windowResizability(.contentSize).defaultPosition(.center).restorationBehavior(.disabled)
            .commandsRemoved()
        MenuBarExtra { MenuItems(m: AppDelegate.model) } label: { MenuLabel(m: AppDelegate.model) }
        Settings { SettingsView(m: AppDelegate.model) }
    }
}
