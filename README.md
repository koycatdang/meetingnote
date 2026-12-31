# MeetingNote

Ghi cuộc họp trên máy Mac và chép lời tiếng Việt, Anh, Tây Ban Nha ngay trên máy. *(English below)*

**[Tải bản mới nhất](https://github.com/koycatdang/meetingnote/releases/latest)**. Cần Mac chip Apple, macOS 15 trở lên.

- Ghi micro của bạn và âm thanh máy đang phát (Teams, Zoom, Meet), chép thành hai phần: Tôi và Người khác.
- Ghi âm và lời thoại nằm trong thư mục `MeetingNotes` trên máy. Chép lời không cần mạng.
- Tìm trong mọi cuộc họp, nghe lại từng câu, sửa chữ, xuất Word và PDF.
- Tóm tắt và dịch là tuỳ chọn. Tóm tắt cần Claude Code của bạn; dịch dùng Claude hoặc bộ dịch của macOS, chạy ngay trên máy. Chỉ khi bạn đồng ý dùng Claude, lời thoại mới được gửi tới Anthropic.

## Mở lần đầu

App chưa được Apple công chứng, nên macOS sẽ chặn ở lần mở đầu tiên:

1. Mở file DMG, kéo MeetingNote vào thư mục Applications, rồi mở từ đó. Khi macOS cảnh báo, chọn Xong.
2. Vào Cài đặt hệ thống → Quyền riêng tư & Bảo mật, kéo xuống phần Bảo mật, bấm **Vẫn mở** cạnh MeetingNote.

Chỉ làm bước 2 với file tải từ trang này và có mã SHA-256 khớp với file `.sha256` đi kèm: `shasum -a 256 <file DMG>`.
Máy do công ty quản lý có thể không cho mở.

## Lưu ý

- Đây là bản đầu tiên. Lời thoại có thể sai: hãy kiểm tra lại những điều quan trọng.
- Nên đeo tai nghe. Khi dùng loa ngoài, lời của người khác có thể lẫn vào phần của bạn.
- Hãy xin phép mọi người trước khi ghi. Nhiều nơi luật yêu cầu điều này.
- Báo lỗi ở [Issues](https://github.com/koycatdang/meetingnote/issues). Trang này công khai, đừng gửi nội dung cuộc họp.

---

## English

Records meetings on a Mac and transcribes Vietnamese, English and Spanish on the Mac itself.
**[Download the latest version](https://github.com/koycatdang/meetingnote/releases/latest)**. Needs Apple silicon and macOS 15 or later.

- Records your microphone and what the Mac plays (Teams, Zoom, Meet) as two parts: Me and Others.
- Audio and transcripts stay in the `MeetingNotes` folder. Transcription works offline.
- Search all meetings, replay any line, correct text, export to Word and PDF.
- Summary and translation are optional. Summaries use your own Claude Code; translation uses Claude or macOS itself, on your Mac. Text goes to Anthropic only after you agree to use Claude.

**First launch.** The app is not notarized by Apple, so macOS blocks it once. Drag it to Applications and open it there, then go
to System Settings → Privacy & Security → Security and press **Open Anyway**. Do this only for a file from this page whose
SHA-256 matches the `.sha256` file beside it. Company-managed Macs may refuse it.

**Please note.** This is the first release, and transcripts can be wrong: check what matters. Headphones are recommended; on
loudspeakers, others' words may show up as yours. Ask everyone before you record. Issues are public, so never post meeting content.
