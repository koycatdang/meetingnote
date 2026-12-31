import SwiftUI

/// What the app is, what it does with a recording, and whose work it stands on.
struct AboutView: View {
    private static func info(_ k: String) -> String { Bundle.main.object(forInfoDictionaryKey: k) as? String ?? "" }
    private static let page = URL(string: info("MNSupportURL").replacingOccurrences(of: "/issues/new", with: ""))
    private static let version = "\(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))"

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 80, height: 80).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "MeetingNote").font(.title.bold())
                    Text("Ghi cuộc họp và chép lời ngay trên máy Mac.")
                    Text("Phiên bản \(Self.version)").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            point("waveform", "Nghe cả hai phía", "Ghi micro của bạn và âm thanh máy đang phát, nên dùng được với Teams, Zoom, Meet hay họp trực tiếp.")
            point("character.bubble", "Tiếng Việt, Anh và Tây Ban Nha", "Tự nhận ra ngôn ngữ của từng câu. Lời thoại có thể sai, hãy kiểm tra lại những điều quan trọng.")
            point("lock", "Riêng tư", "Ghi âm và chép lời chạy trên máy này. Chỉ khi bạn đồng ý dùng Claude để tóm tắt hoặc dịch, phần chữ mới được gửi tới Anthropic; file ghi âm thì không.")
            Divider()
            Text("Dùng tinyasr, tinylid, Silero VAD và Sparkle. Model giọng nói được huấn luyện chủ yếu trên YODAS v3 (CC BY 3.0).")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if let u = Self.page { Button("Trang giới thiệu") { NSWorkspace.shared.open(u) } }
                Button("Giấy phép phần mềm") { Support.licenses() }
                Spacer()
                Button("Kiểm tra bản cập nhật…") { Updater.shared.check() }.disabled(!Updater.shared.available)
            }
        }
        .padding(24).frame(width: 520).fixedSize()
    }
}

/// Opens it from a menu.
struct AboutButton: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View { Button("Giới thiệu về MeetingNote") { openWindow(id: "about"); NSApp.activate() } }
}

/// An icon with a heading and a sentence, as the welcome and this page use it.
func point(_ icon: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
    HStack(alignment: .top, spacing: 12) {
        Image(systemName: icon).font(.title3).foregroundStyle(Color.accentColor).frame(width: 28).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) { Text(title).bold(); Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    }
}
