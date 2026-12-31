"""All the words of the website. The policy must match what the app does: check app/Claude.swift, Log.swift, Support.swift
and Updater.swift whenever they change."""
import os
CONTACT = os.environ.get("MN_CONTACT", "")  # a private address for privacy questions; the site cannot be made final without it
GH = "https://github.com/koycatdang/meetingnote"
SHA = "shasum -a 256 ~/Downloads/MeetingNote-*.dmg"
DATE = {"vi": "31/12/2026", "en": "31 December 2026"}

T = {
"vi": dict(o="en", other="English", n_install="Cài đặt", n_privacy="Quyền riêng tư", n_terms="Điều khoản", n_rel="Các phiên bản", n_bug="Báo lỗi",
  draft="Bản nháp, chưa công bố. Chính sách và điều khoản chưa được luật sư xem.",
  title="MeetingNote: ghi và chép lời cuộc họp trên máy Mac", desc="Ghi cuộc họp trên máy Mac và chép lời tiếng Việt, Anh, Tây Ban Nha ngay trên máy.",
  h1="Họp xong là có biên bản", lead="MeetingNote ghi tiếng của bạn và tiếng của những người trong cuộc gọi, rồi chép lời tiếng Việt, Anh và Tây Ban Nha ngay trên máy Mac.",
  get="Tải cho máy Mac", need="Cần chip Apple và macOS 15 trở lên. File tải khoảng 113 MB.", alt="Cửa sổ MeetingNote: danh sách cuộc họp, lời thoại có giờ và người nói, ghi chú và tóm tắt",
  cap="Cuộc họp trong ảnh là ví dụ.", h_how="Hai nguồn tiếng, một biên bản", me="Tôi", others="Người khác",
  feat=[("Biết câu nào của bạn","Micro và âm thanh máy đang phát được ghi riêng, nên lời thoại chia thành Tôi và Người khác."),
        ("Ba thứ tiếng lẫn nhau","Tiếng Việt, Anh và Tây Ban Nha trong cùng một cuộc họp, app tự nhận ra từng câu."),
        ("Nghe lại đúng câu đó","Bấm vào một câu để nghe lại, sửa chữ sai hoặc đổi tên người nói."),
        ("Tìm trong mọi cuộc họp","Gõ không dấu vẫn ra. Xuất Word, PDF hoặc chép phần tóm tắt vào email."),
        ("Dịch từng dòng","Dùng bộ dịch của macOS ngay trên máy, hoặc Claude nếu bạn chọn."),
        ("Tóm tắt khi bạn cần","Kết luận, quyết định và việc cần làm, viết bằng Claude Code của chính bạn.")],
  h_data="Dữ liệu của bạn ở đâu", cols=["","Nằm ở đâu","Có rời máy không"],
  data=[("Ghi âm và lời thoại","Thư mục MeetingNotes trên máy bạn","Không"),
        ("Chép lời","Chạy trên máy, không cần mạng","Không"),
        ("Dịch bằng macOS","Chạy trên máy. Lần đầu macOS tải gói ngôn ngữ từ Apple","Nội dung thì không"),
        ("Tóm tắt, hoặc dịch bằng Claude","Chữ được gửi tới Anthropic bằng tài khoản Claude của bạn","Có, chỉ sau khi bạn đồng ý. Không gửi ghi âm"),
        ("Kiểm tra bản mới","App hỏi GitHub","Chỉ có yêu cầu mạng, không có nội dung họp")],
  more="Đọc chính sách quyền riêng tư", h_inst="Cài đặt",
  inst=[f'<a href="{GH}/releases/latest">Tải file DMG</a>, mở ra rồi kéo MeetingNote vào thư mục Applications.',
        f"So mã của file với file <code>.sha256</code> trên trang tải. Chỉ mở app khi hai mã giống nhau: <code>{SHA}</code>",
        "Mở MeetingNote từ Applications. macOS sẽ báo không xác minh được nhà phát triển, bạn chọn Xong.",
        "Vào Cài đặt hệ thống → Quyền riêng tư &amp; Bảo mật, kéo xuống phần Bảo mật và bấm <b>Vẫn mở</b> cạnh MeetingNote.",
        "Khi app hỏi, cho phép dùng micro và ghi âm thanh hệ thống."],
  h_know="Nên biết trước khi dùng",
  know=[("App chưa được Apple công chứng","Vì vậy mới có bước 4. Máy do công ty quản lý có thể không cho mở."),
        ("Lời thoại có thể sai","Hãy kiểm tra lại tên, con số và những điều quan trọng. Chưa có số đo độ chính xác trên cuộc họp thật."),
        ("Nên đeo tai nghe","Khi dùng loa ngoài, lời của người khác có thể lẫn vào phần của bạn."),
        ("Hãy xin phép trước khi ghi","Nói với mọi người và chỉ ghi khi họ đồng ý. Nhiều nơi luật yêu cầu điều này.")]),
"en": dict(o="vi", other="Tiếng Việt", n_install="Install", n_privacy="Privacy", n_terms="Terms", n_rel="Releases", n_bug="Report a problem",
  draft="Draft, not published. The policy and terms have not been reviewed by a lawyer.",
  title="MeetingNote: record and transcribe meetings on your Mac", desc="Records meetings on a Mac and transcribes Vietnamese, English and Spanish on the Mac itself.",
  h1="The meeting ends, the notes are ready", lead="MeetingNote records you and the people on your call, and transcribes Vietnamese, English and Spanish on your own Mac.",
  get="Download for Mac", need="Needs Apple silicon and macOS 15 or later. The download is about 113 MB.", alt="The MeetingNote window: meetings, a transcript with times and speakers, notes and a summary",
  cap="The meeting in the picture is an example.", h_how="Two sources of sound, one record", me="Me", others="Others",
  feat=[("It knows which words are yours","Your microphone and what the Mac plays are recorded apart, so the transcript is split into Me and Others."),
        ("Three languages in one meeting","Vietnamese, English and Spanish can be mixed. The app recognises each sentence."),
        ("Hear that sentence again","Click a line to play it, correct a word or rename a speaker."),
        ("Search every meeting","Vietnamese works without accents. Export to Word or PDF, or copy the summary into an email."),
        ("Translation line by line","With macOS itself, on your Mac, or with Claude if you choose."),
        ("A summary when you want one","Conclusions, decisions and action items, written by your own Claude Code.")],
  h_data="Where your data is", cols=["","Where it is","Does it leave the Mac?"],
  data=[("Audio and transcripts","The MeetingNotes folder on your Mac","No"),
        ("Transcription","Runs on the Mac and works offline","No"),
        ("Translation by macOS","Runs on the Mac. macOS first downloads language packs from Apple","Not the content"),
        ("Summary, or translation by Claude","Text goes to Anthropic through your own Claude account","Yes, only after you agree. Never audio"),
        ("Checking for a new version","The app asks GitHub","Only the network request, no meeting content")],
  more="Read the privacy policy", h_inst="Install",
  inst=[f'<a href="{GH}/releases/latest">Download the DMG</a>, open it and drag MeetingNote to Applications.',
        f"Compare the file with the <code>.sha256</code> file on the download page. Open the app only if they match: <code>{SHA}</code>",
        "Open MeetingNote from Applications. macOS says it cannot verify the developer. Choose Done.",
        "Go to System Settings → Privacy &amp; Security, scroll to Security and press <b>Open Anyway</b> beside MeetingNote.",
        "When the app asks, allow the microphone and system audio recording."],
  h_know="Good to know first",
  know=[("The app is not notarized by Apple","That is why step 4 exists. A Mac managed by a company may refuse the app."),
        ("Transcripts can be wrong","Check names, numbers and anything that matters. Accuracy on real meetings has not been measured yet."),
        ("Headphones work best","On loudspeakers, other people's words may show up as yours."),
        ("Ask before you record","Tell everyone, and record only when they agree. Many places require this by law.")]),
}

_vi = f'Hỏi chung và báo lỗi: <a href="{GH}/issues">trang Issues</a>. Trang này công khai, đừng gửi nội dung cuộc họp. ' + (f'Câu hỏi riêng tư: <!--email_off--><a href="mailto:{CONTACT}">{CONTACT}</a><!--/email_off-->.' if CONTACT else "<b>Câu hỏi riêng tư: chưa có địa chỉ, cần bổ sung trước khi công bố.</b>")
_en = f'General questions and faults: <a href="{GH}/issues">the Issues page</a>. It is public, so never post meeting content. ' + (f'Private questions: <!--email_off--><a href="mailto:{CONTACT}">{CONTACT}</a><!--/email_off-->.' if CONTACT else "<b>Private questions: no address yet, needed before publishing.</b>")

DOCS = {
"vi": {
"privacy": ("Quyền riêng tư", "MeetingNote giữ gì trên máy, gửi gì đi và khi nào.", f'''
<p>Cập nhật {DATE["vi"]}, cho MeetingNote 0.3.4.</p>
<p><b>Tóm lại:</b> app không gửi gì tới máy chủ của chúng tôi, và chúng tôi không nhận được nội dung cuộc họp của bạn. App không có tài khoản, quảng cáo hay công cụ theo dõi. Nội dung chỉ rời máy khi bạn đồng ý dùng Claude, hoặc khi bạn tự gửi file cho ai đó.</p>
<h2>Những gì nằm trên máy bạn</h2><ul>
<li><b>Cuộc họp:</b> ghi âm, lời thoại, bản dịch, ghi chú và tóm tắt, trong thư mục <code>MeetingNotes</code>. Trong Cài đặt, bạn có thể chọn không giữ file ghi âm.</li>
<li><b>Cài đặt:</b> ngôn ngữ, micro, danh sách từ riêng và các lựa chọn khác.</li>
<li><b>Nhật ký kỹ thuật</b> trong <code>~/Library/Logs/MeetingNote</code>: giờ mở app, phiên bản, mã lỗi. App không ghi tên cuộc họp, lời thoại hay ghi chú vào đó.</li></ul>
<p>App không tự mã hoá các file này. Ai dùng được tài khoản máy Mac của bạn đều mở được. Bạn nên bật FileVault.</p>
<h2>Những gì rời máy, và khi nào</h2><ul>
<li><b>Tóm tắt bằng Claude:</b> tên cuộc họp, ghi chú và lời thoại được gửi tới Anthropic.</li>
<li><b>Dịch bằng Claude:</b> những dòng cần dịch được gửi tới Anthropic.</li></ul>
<p>App hỏi bạn trước lần đầu dùng Claude và không bao giờ gửi ghi âm. Việc gửi đi qua Claude Code trên máy, bằng tài khoản của bạn, nên theo điều khoản và chính sách giữa bạn và Anthropic. Muốn không gửi gì, bạn đừng bấm Tóm tắt, tắt tự động tóm tắt và chọn dịch bằng macOS.</p><ul>
<li><b>Dịch bằng macOS:</b> Apple cho biết nội dung được xử lý trên máy. Apple có thể thu thập số liệu sử dụng, không gồm nội dung. Gói ngôn ngữ được tải từ Apple.</li>
<li><b>Kiểm tra bản mới:</b> app gọi tới GitHub. Như mọi trang web, GitHub thấy địa chỉ mạng, phiên bản app và giờ gọi. App xin phép trước khi tự kiểm tra; từ bản 0.3.5 có công tắc trong Cài đặt.</li>
<li><b>Báo lỗi:</b> app chỉ tạo file trên máy, gồm nhật ký, tối đa ba báo cáo sự cố gần nhất của macOS và số phiên bản. Bạn xem rồi tự quyết định có gửi không.</li></ul>
<h2>Quyền mà app xin</h2><p>Micro, để ghi tiếng của bạn. Ghi âm thanh hệ thống, để ghi tiếng của người trong cuộc gọi. Để nhắc bạn ghi, app xem ứng dụng nào đang dùng micro, không nghe nội dung. Bạn có thể tắt lời nhắc này.</p>
<h2>Người khác trong cuộc họp</h2><p>Bản ghi có tiếng và lời của người khác. Bạn là người quyết định ghi, giữ và chia sẻ, nên hãy xin phép họ trước, kể cả khi định dùng Claude.</p>
<h2>Xoá dữ liệu</h2><p>Trong app, chuyển cuộc họp vào Thùng rác rồi đổ Thùng rác. Để xoá hết, xoá thư mục <code>MeetingNotes</code>, <code>~/Library/Logs/MeetingNote</code> và app. Chúng tôi không giữ bản nào để xoá hộ.</p>
<h2>Trang web này</h2><p>Chúng tôi không đặt cookie hay công cụ theo dõi, và không lưu nhật ký người xem. Trang chạy trên máy chủ thuê của Oracle và đi qua mạng Cloudflare, nên Cloudflare thấy địa chỉ mạng của người xem và có thể đặt cookie kỹ thuật để chặn truy cập xấu.</p>
<h2>Liên hệ</h2><p>{_vi}</p>'''),
"terms": ("Điều khoản sử dụng", "Điều khoản khi dùng MeetingNote.", f'''
<p>Cập nhật {DATE["vi"]}. Khi cài hoặc dùng MeetingNote, bạn đồng ý với những điều dưới đây.</p>
<h2>Dùng app</h2><p>Bạn được cài và dùng MeetingNote cho việc cá nhân hoặc công việc. Mã nguồn được mở theo <a href="https://github.com/koycatdang/meetingnote">giấy phép Apache 2.0</a>: bạn được sửa và phát hành bản của mình, nhưng phải dùng tên và biểu tượng khác. Các thành phần khác trong app theo giấy phép riêng của chúng, xem trong menu Trợ giúp.</p>
<h2>Ghi âm người khác</h2><p>Bạn chịu trách nhiệm báo cho mọi người, có được sự đồng ý khi luật yêu cầu, và tuân theo quy định của nơi bạn làm việc. Không dùng app để ghi lén.</p>
<h2>Lời thoại, bản dịch và tóm tắt</h2><p>Máy làm ra những phần này và có thể sai hoặc thiếu. Hãy đối chiếu với bản ghi âm trước khi dựa vào chúng cho hợp đồng, việc pháp lý, y tế, tài chính hay quyết định quan trọng khác.</p>
<h2>Dịch vụ của bên khác</h2><p>Claude, macOS và GitHub theo điều khoản riêng của Anthropic, Apple và GitHub. Chi phí dùng Claude, nếu có, do bạn trả.</p>
<h2>Không bảo đảm</h2><p>Đây là phiên bản đầu. App được cung cấp như hiện có. Trong phạm vi luật cho phép, chúng tôi không bảo đảm app luôn chạy đúng và không chịu trách nhiệm về thiệt hại do mất bản ghi hoặc lời thoại sai. Điều này không làm mất những quyền mà luật dành cho người tiêu dùng.</p>
<h2>Thay đổi</h2><p>Khi điều khoản thay đổi, ngày ở đầu trang sẽ đổi theo.</p><h2>Liên hệ</h2><p>{_vi}</p>''')},
"en": {
"privacy": ("Privacy", "What MeetingNote keeps on your Mac, what it sends, and when.", f'''
<p>Updated {DATE["en"]}, for MeetingNote 0.3.4.</p>
<p><b>In short:</b> the app sends nothing to any server of ours, and we never receive your meetings. The app has no accounts, advertising or tracking. Content leaves your Mac only when you agree to use Claude, or when you send a file to someone yourself.</p>
<h2>What stays on your Mac</h2><ul>
<li><b>Meetings:</b> audio, transcript, translations, notes and summary, in the <code>MeetingNotes</code> folder. In Settings you can choose not to keep the audio.</li>
<li><b>Settings:</b> language, microphone, your own word list and other choices.</li>
<li><b>A technical log</b> in <code>~/Library/Logs/MeetingNote</code>: launch times, versions, error codes. The app does not write meeting titles, transcripts or notes to it.</li></ul>
<p>The app does not encrypt these files itself. Anyone who can use your Mac account can open them. We recommend turning on FileVault.</p>
<h2>What leaves your Mac, and when</h2><ul>
<li><b>Summary by Claude:</b> the meeting's title, notes and transcript go to Anthropic.</li>
<li><b>Translation by Claude:</b> the lines to translate go to Anthropic.</li></ul>
<p>The app asks before Claude is first used, and never sends audio. The text goes through Claude Code on your Mac, under your own account, so the terms and policies between you and Anthropic apply. To send nothing, do not press Summarize, turn automatic summaries off and choose translation by macOS.</p><ul>
<li><b>Translation by macOS:</b> Apple says content is processed on the device. Apple may collect usage figures, without content. Language packs come from Apple.</li>
<li><b>Checking for a new version:</b> the app contacts GitHub. As with any website, GitHub sees the network address, the app's version and the time. The app asks before it checks by itself; from version 0.3.5 there is a switch in Settings.</li>
<li><b>Error reports:</b> the app only makes a file on your Mac, with the log, up to three recent macOS crash reports and version numbers. You look at it and decide whether to send it.</li></ul>
<h2>Permissions the app asks for</h2><p>The microphone, to record you. System audio recording, to record the others on the call. To offer to record, the app sees which apps are using the microphone, but does not listen. You can turn the offer off.</p>
<h2>Other people in the meeting</h2><p>A recording holds other people's voices and words. You decide to record, keep and share it, so ask them first, also when you plan to use Claude.</p>
<h2>Deleting data</h2><p>Move a meeting to the Trash in the app, then empty the Trash. To remove everything, delete the <code>MeetingNotes</code> folder, <code>~/Library/Logs/MeetingNote</code> and the app. We hold no copy to delete for you.</p>
<h2>This website</h2><p>We set no cookies or tracking, and keep no log of visitors. The site runs on a server rented from Oracle and passes through Cloudflare, which sees visitors' network addresses and may set a technical cookie to stop abuse.</p>
<h2>Contact</h2><p>{_en}</p>'''),
"terms": ("Terms of use", "The terms for using MeetingNote.", f'''
<p>Updated {DATE["en"]}. By installing or using MeetingNote you agree to the following.</p>
<h2>Using the app</h2><p>You may install and use MeetingNote for personal or work purposes. The source is open under the <a href="https://github.com/koycatdang/meetingnote">Apache 2.0 licence</a>: you may change it and publish your own version, under another name and icon. Other parts of the app follow their own licences, listed in the Help menu.</p>
<h2>Recording other people</h2><p>You are responsible for telling everyone, for getting consent where the law requires it, and for following your workplace's rules. Do not use the app to record in secret.</p>
<h2>Transcripts, translations and summaries</h2><p>These are made by machine and may be wrong or incomplete. Check them against the audio before relying on them for contracts, or for legal, medical, financial or other important decisions.</p>
<h2>Services of others</h2><p>Claude, macOS and GitHub follow the terms of Anthropic, Apple and GitHub. Any cost of using Claude is yours.</p>
<h2>No warranty</h2><p>This is an early version, provided as it is. As far as the law allows, we do not promise that the app always works, and we are not liable for losses from missing recordings or wrong transcripts. This does not remove rights the law gives consumers.</p>
<h2>Changes</h2><p>When these terms change, the date at the top changes too.</p><h2>Contact</h2><p>{_en}</p>''')}}

TA, SP = "https://github.com/dkaraush/tinyasr", "https://sparkle-project.org"
SV = "https://github.com/snakers4/silero-vad"
T["vi"].update(n_tech="Công nghệ", h_tech="Bên trong MeetingNote có gì",
  tech_lead="Mọi model chép lời đều là nguồn mở, nằm sẵn trong app và chạy trên máy bạn.", m_cols=["Việc","Model","Cỡ","Giấy phép","Sai trên 100 từ"],
  models=[("Chép tiếng Việt",f'<a href="{TA}">tinyasr</a>, Zipformer INT4',"41 MB","Apache-2.0","6,8"),
          ("Chép tiếng Anh",f'<a href="{TA}">tinyasr</a>, Zipformer INT4',"38 MB","Apache-2.0","7,8"),
          ("Chép tiếng Tây Ban Nha",f'<a href="{TA}">tinyasr</a>, Zipformer INT4',"37 MB","Apache-2.0","5,7"),
          ("Nhận ra ngôn ngữ",f'<a href="{TA}">tinylid</a>, từ Whisper tiny',"4 MB","Apache-2.0 và MIT","–"),
          ("Nhận ra lúc có tiếng nói",f'<a href="{SV}">Silero VAD</a>',"2 MB","MIT","–")],
  m_note=f'Số từ sai do <a href="{TA}">tác giả tinyasr công bố</a>, đo trên bộ giọng đọc FLEURS. Họp thật có tạp âm và nói chen nên sẽ sai nhiều hơn; chúng tôi chưa đo.',
  tools=[("Tóm tắt","Claude của Anthropic, qua Claude Code của bạn. Bạn chọn Opus, Sonnet, Haiku hoặc để mặc định."),
         ("Dịch","Bộ dịch có sẵn của macOS, hoặc Claude."),
         ("Ghi âm và giao diện","Viết bằng Swift, SwiftUI và Core Audio. Phần chép lời viết bằng Rust."),
         ("Cập nhật",f'<a href="{SP}">Sparkle</a> 2.11.2. Mỗi bản cập nhật có chữ ký, app từ chối file bị sửa.')],
  marks="Claude, Anthropic, macOS, Swift và các tên khác thuộc về chủ sở hữu của chúng. Các bên này không bảo trợ và không liên kết với MeetingNote.")
T["en"].update(n_tech="Technology", h_tech="What is inside MeetingNote",
  tech_lead="Every transcription model is open source, comes with the app and runs on your Mac.", m_cols=["Job","Model","Size","Licence","Errors per 100 words"],
  models=[("Vietnamese",f'<a href="{TA}">tinyasr</a>, Zipformer INT4',"41 MB","Apache-2.0","6.8"),
          ("English",f'<a href="{TA}">tinyasr</a>, Zipformer INT4',"38 MB","Apache-2.0","7.8"),
          ("Spanish",f'<a href="{TA}">tinyasr</a>, Zipformer INT4',"37 MB","Apache-2.0","5.7"),
          ("Recognising the language",f'<a href="{TA}">tinylid</a>, from Whisper tiny',"4 MB","Apache-2.0 and MIT","–"),
          ("Detecting speech",f'<a href="{SV}">Silero VAD</a>',"2 MB","MIT","–")],
  m_note=f'Error figures are <a href="{TA}">published by the authors of tinyasr</a>, on the FLEURS set of read speech. Real meetings have noise and people talking over each other, so expect more; we have not measured it.',
  tools=[("Summary","Claude by Anthropic, through your own Claude Code. Choose Opus, Sonnet, Haiku or the default."),
         ("Translation","The translator built into macOS, or Claude."),
         ("Recording and interface","Written in Swift, SwiftUI and Core Audio. The transcription engine is written in Rust."),
         ("Updates",f'<a href="{SP}">Sparkle</a> 2.11.2. Every update is signed, and the app refuses altered files.')],
  marks="Claude, Anthropic, macOS, Swift and other names belong to their owners, who neither sponsor nor are affiliated with MeetingNote.")

for l, src, lead in (("vi", "Mã nguồn trên GitHub", "MeetingNote là phần mềm nguồn mở theo giấy phép Apache 2.0. Bạn có thể xem mã, báo lỗi hoặc tự làm bản riêng trên <a href=\"{}\">GitHub</a>. "),
                     ("en", "Source on GitHub", "MeetingNote is open source under the Apache 2.0 licence. Read the code, report a problem or build your own version on <a href=\"{}\">GitHub</a>. ")):
    T[l]["src"] = src
    T[l]["tech_lead"] = lead.format("https://github.com/koycatdang/meetingnote") + T[l]["tech_lead"]
