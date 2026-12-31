import AVFoundation
import SwiftUI

/// The first launch: what the app does, both permissions with a sound check, and the manners of recording.
struct Welcome: View {
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @AppStorage("watchCalls") private var watchCalls = true
    @AppStorage("hotKey") private var hotKey = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch page {
            case 0:
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64).accessibilityHidden(true)
                    Text("Chào mừng đến MeetingNote").font(.title2.bold())
                }
                point("waveform", "Ghi và chép lời ngay trên máy", "Micro của bạn và âm thanh máy đang phát được chép thành hai phần: Tôi và Người khác. Không có gì rời khỏi máy.")
                point("person.2", "Dùng với mọi app họp", "Teams, Zoom, Meet hay họp trực tiếp. Tiếng Việt, Anh và Tây Ban Nha, kể cả lẫn nhau trong một cuộc họp.")
                point("folder", "Biên bản là của bạn", "Mỗi cuộc họp là một thư mục trong MeetingNotes, đọc được bằng app nào cũng được.")
                point("sparkles", "Tóm tắt và dịch là tuỳ chọn", "Tóm tắt cần Claude Code. Dịch dùng Claude hoặc bộ dịch của macOS. Chỉ khi bạn đồng ý dùng Claude, lời thoại mới được gửi tới Anthropic.")
            case 1:
                Text("Micro và âm thanh máy").font(.title2.bold())
                Text("macOS sẽ hỏi hai quyền: micro để ghi giọng bạn, và ghi âm thanh hệ thống để ghi người khác. Hãy bấm Cho phép ở cả hai, rồi thử bên dưới.").fixedSize(horizontal: false, vertical: true)
                SoundRows(m: m)
            default:
                Text("Trước khi ghi").font(.title2.bold())
                point("hand.raised", "Xin phép mọi người", "Nhiều nơi luật yêu cầu báo trước hoặc được đồng ý mới được ghi âm. Hãy nói một câu ngay đầu cuộc họp.")
                Toggle(isOn: $watchCalls) { Text("Nhắc tôi ghi khi một app họp bắt đầu dùng micro") }
                Toggle(isOn: $hotKey) { Text("Bắt đầu và dừng ghi bằng ⌃⌥R từ mọi app") }.onChange(of: hotKey) { HotKey.update() }
                Text("MeetingNote cũng nằm trên thanh menu, kể cả khi đóng cửa sổ này.").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack {
                Text("\(page + 1)/3").foregroundStyle(.secondary).accessibilityLabel("Bước \(page + 1) trên 3")
                Spacer()
                if page > 0 { Button("Quay lại") { page -= 1 } }
                Button(page == 2 ? L("Bắt đầu dùng") : L("Tiếp tục")) {
                    if page < 2 { page += 1 } else { UserDefaults.standard.set(true, forKey: "welcomed"); dismiss() }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 520, height: 470).interactiveDismissDisabled()
    }
}
