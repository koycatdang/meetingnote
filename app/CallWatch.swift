import AppKit
import Carbon.HIToolbox
import CoreAudio
import SwiftUI

/// Notices that a meeting app has begun to use the microphone, and offers to record. It only asks macOS which apps are using
/// one; it hears nothing.
@MainActor
final class CallWatch {
    nonisolated static let apps: [(String, String)] = [
        ("us.zoom", "Zoom"), ("com.microsoft.teams", "Teams"), ("com.cisco.webex", "Webex"), ("com.webex", "Webex"), ("com.tinyspeck.slack", "Slack"),
        ("com.apple.FaceTime", "FaceTime"), ("com.google.Chrome", "Chrome"), ("com.brave.Browser", "Brave"), ("com.microsoft.edgemac", "Edge"),
        ("com.apple.WebKit", "Safari"), ("com.apple.Safari", "Safari"), ("org.mozilla.firefox", "Firefox"), ("company.thebrowser", "Arc"),
        ("com.vng.zalo", "Zalo"), ("net.whatsapp", "WhatsApp"), ("org.telegram", "Telegram"), ("com.hnc.Discord", "Discord"), ("com.skype", "Skype"),
    ]
    static var on: Bool { UserDefaults.standard.object(forKey: "watchCalls") as? Bool ?? true }

    private var timer: Timer?
    private var seen = 0, gone = 0, asked = false
    private(set) var panel: NSPanel?
    private let model: Model
    init(_ m: Model) { model = m }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer?.tolerance = 1
    }

    private func look() {
        guard Self.on else { close(); return }
        let app = Self.name(of: Self.usingMicrophone())
        if app == nil { gone += 1; seen = 0; if gone >= 5 { asked = false; close() }; return }
        gone = 0; seen += 1
        if model.state != .idle { asked = true; close(); return }    // already recording this one
        if seen >= 2, !asked, !model.checking { asked = true; ask(app!) }
    }

    nonisolated static func name(of ids: [String]) -> String? {
        for i in ids { if let a = apps.first(where: { i.lowercased().hasPrefix($0.0.lowercased()) }) { return a.1 } }
        return nil
    }

    nonisolated static func usingMicrophone() -> [String] {
        func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        }
        var a = address(kAudioHardwarePropertyProcessObjectList), n: UInt32 = 0
        let sys = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
        var ps = [AudioObjectID](repeating: 0, count: Int(n) / 4)
        guard AudioObjectGetPropertyData(sys, &a, 0, nil, &n, &ps) == noErr else { return [] }
        return ps.prefix(Int(n) / 4).compactMap { p in
            var on: UInt32 = 0, size: UInt32 = 4
            a = address(kAudioProcessPropertyIsRunningInput)
            guard AudioObjectGetPropertyData(p, &a, 0, nil, &size, &on) == noErr, on != 0 else { return nil }
            var id: Unmanaged<CFString>?
            size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size); a = address(kAudioProcessPropertyBundleID)
            guard AudioObjectGetPropertyData(p, &a, 0, nil, &size, &id) == noErr else { return nil }
            return id?.takeRetainedValue() as String?
        }
    }

    private func close() { panel?.close(); panel = nil }

    /// A small window that takes neither the focus nor a permission; it goes away by itself.
    func ask(_ app: String) {
        let view = HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text("\(app) đang dùng micro. Ghi cuộc họp này?").fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Ghi") { [weak self] in self?.close(); self?.model.start() }.buttonStyle(.borderedProminent).tint(.red)
                    Button("Không") { [weak self] in self?.close() }
                }
            }
        }.padding(16).frame(width: 330, alignment: .leading)
        let p = NSPanel(contentRect: .zero, styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        p.titleVisibility = .hidden; p.titlebarAppearsTransparent = true; p.title = "MeetingNote"
        p.level = .floating; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let h = NSHostingView(rootView: view)
        p.contentView = h; p.setContentSize(h.fittingSize)
        if let s = NSScreen.main?.visibleFrame { p.setFrameTopLeftPoint(NSPoint(x: s.maxX - p.frame.width - 16, y: s.maxY - 16)) }
        p.orderFrontRegardless()
        panel = p
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self, weak p] in if let p, self?.panel === p { self?.close() } }
    }
}

/// ⌃⌥R from any app, when switched on in Settings. Needs no permission.
@MainActor
enum HotKey {
    private static var key: EventHotKeyRef?
    private static var handler: EventHandlerRef?
    static func update() {
        let want = UserDefaults.standard.bool(forKey: "hotKey")
        if !want { if let key { UnregisterEventHotKey(key) }; key = nil; return }
        guard key == nil else { return }
        if handler == nil {
            var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                MainActor.assumeIsolated { AppDelegate.model.toggle() }
                return noErr
            }, 1, &kind, nil, &handler)
        }
        RegisterEventHotKey(UInt32(kVK_ANSI_R), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x4D4E_4F54, id: 1), GetApplicationEventTarget(), 0, &key)
    }
}

struct MenuLabel: View {
    @ObservedObject var m: Model
    var body: some View {
        if m.state == .recording {
            HStack { Image(systemName: "record.circle.fill"); Text(clock(m.elapsed)) }.accessibilityLabel("Đang ghi, \(clock(m.elapsed))")
        } else { Image(systemName: "waveform").accessibilityLabel("MeetingNote") }
    }
}

struct MenuItems: View {
    @ObservedObject var m: Model
    @ObservedObject private var updater = Updater.shared
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button(m.state == .recording ? L("Dừng ghi") : L("Bắt đầu ghi")) { m.toggle() }.disabled(m.state == .starting || m.state == .finishing)
        if m.state == .recording {
            Button("Đánh dấu quyết định") { m.mark(L("Quyết định")) }
            Button("Đánh dấu việc cần làm") { m.mark(L("Việc cần làm")) }
        }
        Divider()
        Button("Mở MeetingNote") { openWindow(id: "main"); NSApp.activate() }
        if let v = updater.found { Button("Cập nhật lên \(v)…") { NSApp.activate(); updater.check() }.disabled(m.busy) }
        AboutButton()
        Button("Thoát MeetingNote") { NSApp.terminate(nil) }
    }
}
