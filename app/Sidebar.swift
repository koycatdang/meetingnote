import SwiftUI

struct Sidebar: View {
    @ObservedObject var m: Model
    @ObservedObject var library: Library
    @State private var query = ""
    @State private var deleting: Library.Item?

    private var picked: Binding<URL?> {
        Binding(get: { m.file?.folder.standardizedFileURL }, set: { if let u = $0 { m.open(u) } })
    }

    var body: some View {
        let found = library.found(query)
        List(selection: picked) {
            ForEach(found) { i in
                VStack(alignment: .leading, spacing: 2) {
                    Text(i.title.isEmpty ? L("Cuộc họp") : i.title).lineLimit(1)
                    Text("\(i.started.formatted(date: .abbreviated, time: .shortened)) · \(clock(i.elapsed))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                .padding(.vertical, 2).accessibilityElement(children: .combine)
                .contextMenu {
                    Button("Mở biên bản bằng app khác") { NSWorkspace.shared.open(MeetingFile(folder: i.folder, started: i.started).note) }
                    Button("Hiện trong Finder") { NSWorkspace.shared.activateFileViewerSelecting([i.folder]) }
                    Divider()
                    Button("Chuyển vào Thùng rác…", role: .destructive) { deleting = i }
                }
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Tìm trong mọi cuộc họp")
        .overlay {
            if found.isEmpty {
                Text(query.isEmpty ? L("Các cuộc họp đã ghi sẽ hiện ở đây.") : L("Không có cuộc họp nào khớp.")).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            }
        }
        // a recording stays on screen; the others can still be read through the menu of each
        .disabled(false).opacity(m.busy ? 0.6 : 1).help(m.busy ? L("Đang ghi: dừng ghi để mở cuộc họp khác, hoặc bấm chuột phải để đọc biên bản.") : "")
        .alert("Chuyển cuộc họp vào Thùng rác?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { i in
            Button("Chuyển vào Thùng rác", role: .destructive) { m.delete(i.folder) }
            Button("Huỷ", role: .cancel) {}
        } message: { i in
            Text("“\(i.title.isEmpty ? L("Cuộc họp") : i.title)”, cả biên bản và file ghi âm. Bạn có thể lấy lại từ Thùng rác.")
        }
    }
}

/// One line of the transcript. In a finished meeting it can be played, corrected and given to another speaker.
struct LineView: View {
    @ObservedObject var m: Model
    @ObservedObject var player: Player
    let l: Line, audio: [URL], next: Double
    @State private var editing = false
    @State private var text = ""
    @State private var naming = false
    @State private var name = ""
    @FocusState private var focused: Bool

    private var now: Bool { player.playing && player.time >= l.start - 0.2 && player.time < next - 0.2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if audio.isEmpty { Text(clock(l.start)).monospacedDigit() }
                else {
                    Button { player.play(audio, from: l.start) } label: { Label(clock(l.start), systemImage: "play.fill").labelStyle(.titleAndIcon).monospacedDigit() }
                        .buttonStyle(.plain).help("Nghe từ đây").accessibilityLabel("Nghe từ \(clock(l.start))")
                }
                Text(speakerName(l.speaker)).bold()
                if !l.lang.isEmpty { Text(l.lang) }
            }.font(.caption).foregroundStyle(l.speaker == "Tôi" ? Color.accentColor : .secondary)
            if editing {
                TextField("Lời thoại", text: $text, axis: .vertical).textFieldStyle(.roundedBorder).focused($focused)
                    .onSubmit(done).onExitCommand { editing = false }
                HStack { Button("Lưu", action: done); Button("Huỷ") { editing = false } }.controlSize(.small)
            } else {
                Text(l.text).textSelection(.enabled)
                if let t = l.translation, t != l.text { Text(t).foregroundStyle(.secondary).textSelection(.enabled) }
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading)
        .background(now ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .contextMenu {
            Button("Sửa câu này") { text = l.text; editing = true; focused = true }.disabled(m.busy)
            Button("Đổi tên người nói…") { name = ["Tôi", "Người khác", "Ghi âm"].contains(l.speaker) ? "" : l.speaker; naming = true }.disabled(m.busy)
            Button("Chép câu này") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(l.text, forType: .string) }
        }
        .alert("Tên người nói", isPresented: $naming) {
            TextField("Tên", text: $name)
            Button("Đổi mọi câu của \(speakerName(l.speaker))") { m.rename(l.id, to: name, all: true) }
            Button("Chỉ câu này") { m.rename(l.id, to: name, all: false) }
            Button("Huỷ", role: .cancel) {}
        }
    }
    private func done() { m.edit(l.id, text); editing = false }
}

struct PlayerBar: View {
    @ObservedObject var player: Player
    let audio: [URL]
    var body: some View {
        HStack(spacing: 8) {
            Button { player.toggle(audio) } label: { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                .accessibilityLabel(player.playing ? L("Tạm dừng") : L("Nghe lại"))
            if player.playing || player.time > 0 { Text(clock(player.time)).monospacedDigit().foregroundStyle(.secondary) }
        }
    }
}
