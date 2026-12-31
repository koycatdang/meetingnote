# MeetingNote

Ghi cuộc họp trên máy Mac và chép lời tiếng Việt, Anh, Tây Ban Nha ngay trên máy. *([English](README.md))*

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

- Đây là những bản đầu tiên. Lời thoại có thể sai: hãy kiểm tra lại những điều quan trọng.
- Nên đeo tai nghe. Khi dùng loa ngoài, lời của người khác có thể lẫn vào phần của bạn.
- Hãy xin phép mọi người trước khi ghi. Nhiều nơi luật yêu cầu điều này.
- Báo lỗi ở [Issues](https://github.com/koycatdang/meetingnote/issues). Trang này công khai, đừng gửi nội dung cuộc họp.
- Mã nguồn mở theo giấy phép [Apache 2.0](LICENSE). Cách build: xem [README tiếng Anh](README.md#building-from-source).
