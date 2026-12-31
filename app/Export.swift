import AppKit
import CoreText
import UniformTypeIdentifiers

/// A meeting as a formatted document: Word, PDF, or pasted into an email.
@MainActor
enum Export {
    enum Kind: CaseIterable { case word, pdf
        var type: UTType { self == .pdf ? .pdf : UTType(filenameExtension: "docx")! }
        var name: String { self == .pdf ? "PDF" : "Word" }
    }

    /// Black on white whatever the app looks like, since it leaves the app.
    static func document(_ r: Record, transcript: Bool = true) -> NSAttributedString {
        let out = NSMutableAttributedString()
        func add(_ s: String, size: CGFloat = 11, bold: Bool = false, grey: Bool = false, before: CGFloat = 0, after: CGFloat = 4, indent: CGFloat = 0, lead: String? = nil) {
            let p = NSMutableParagraphStyle()
            p.paragraphSpacingBefore = before; p.paragraphSpacing = after; p.lineHeightMultiple = 1.1
            p.headIndent = indent; p.firstLineHeadIndent = max(0, indent - 12)
            let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
            let base: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: p, .foregroundColor: grey ? NSColor(white: 0.4, alpha: 1) : NSColor(white: 0, alpha: 1)]
            if let lead { out.append(NSAttributedString(string: lead, attributes: base.merging([.font: NSFont.boldSystemFont(ofSize: size)]) { $1 })) }
            out.append(NSAttributedString(string: s + "\n", attributes: base))
        }
        func list(_ t: String, _ xs: [String]) {
            guard !xs.isEmpty else { return }
            add(t, size: 12, bold: true, before: 6)
            for x in xs { add("•  " + x, after: 2, indent: 12) }
        }
        add(r.title.isEmpty ? L("Cuộc họp") : r.title, size: 20, bold: true, after: 2)
        add("\(r.started.formatted(date: .long, time: .shortened))  ·  \(clock(r.elapsed))", grey: true, after: 10)
        if let s = r.summary {
            add(L("Tóm tắt"), size: 14, bold: true, before: 6)
            add(s.overview)
            list(Heading.decisions, s.decisions)
            list(Heading.actions, s.actions.map(\.line))
            list(L("Câu hỏi còn mở"), s.questions)
        }
        if !r.notes.isEmpty {
            add(L("Ghi chú"), size: 14, bold: true, before: 10)
            for l in r.notes.components(separatedBy: "\n") { add(l, after: 2) }
        }
        if transcript, !r.lines.isEmpty {
            add(L("Lời thoại"), size: 14, bold: true, before: 10)
            for p in paragraphs(r.lines) {
                add(p.text, before: 2, after: p.translation == nil ? 6 : 1, lead: "[\(clock(p.start))] \(speakerName(p.speaker)): ")
                if let t = p.translation { add(t, grey: true, after: 6, indent: 12) }
            }
        }
        return out
    }

    static func data(_ r: Record, _ k: Kind) throws -> Data {
        let doc = document(r)
        if k == .word {
            return try doc.data(from: NSRange(location: 0, length: doc.length),
                                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML, .title: r.title])
        }
        let page = CGRect(x: 0, y: 0, width: 595, height: 842), out = NSMutableData()     // A4
        var box = page
        guard let sink = CGDataConsumer(data: out), let g = CGContext(consumer: sink, mediaBox: &box, [kCGPDFContextTitle: r.title] as CFDictionary) else { throw AppError(L("Không tạo được PDF")) }
        let set = CTFramesetterCreateWithAttributedString(doc)
        var at = 0, n = 1
        while at < doc.length {
            g.beginPDFPage(nil)
            let f = CTFramesetterCreateFrame(set, CFRange(location: at, length: 0), CGPath(rect: page.insetBy(dx: 56, dy: 60), transform: nil), nil)
            CTFrameDraw(f, g)
            let foot = CTLineCreateWithAttributedString(NSAttributedString(string: "\(n)", attributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor(white: 0.4, alpha: 1)]))
            g.textPosition = CGPoint(x: page.midX - 3, y: 32); CTLineDraw(foot, g)
            g.endPDFPage()
            let used = CTFrameGetVisibleStringRange(f).length
            guard used > 0 else { break }
            at += used; n += 1
        }
        g.closePDF()
        return out as Data
    }

    static func save(_ r: Record, _ k: Kind) throws {
        let p = NSSavePanel()
        p.allowedContentTypes = [k.type]
        let bad = CharacterSet(charactersIn: "/:\\").union(.controlCharacters)
        p.nameFieldStringValue = (r.title.isEmpty ? L("Cuộc họp") : r.title).components(separatedBy: bad).joined(separator: "-") + " " + r.started.formatted(.iso8601.year().month().day())
        guard p.runModal() == .OK, let u = p.url else { return }
        try data(r, k).write(to: u, options: .atomic)
        NSWorkspace.shared.activateFileViewerSelecting([u])
    }

    /// The summary and notes without the transcript, ready to paste into an email or a chat.
    static func copy(_ r: Record) {
        let d = document(r, transcript: r.summary == nil && r.notes.isEmpty)
        let b = NSPasteboard.general
        b.clearContents(); b.writeObjects([d])
    }
}
