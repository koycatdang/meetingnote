import NaturalLanguage
import SwiftUI
import Translation

enum Translator: String { case claude, apple }

/// Translation by macOS itself, on this Mac. The system hands out a session only to a view in a window, and one session
/// reads one language: a batch waits here until `appleTranslation` serves it, also while the window is closed.
@MainActor
final class AppleTranslate: ObservableObject {
    @Published fileprivate var config: TranslationSession.Configuration?
    struct NoLanguage: Error {}
    private var job: (texts: [String], done: (Result<[Int: String], Error>) -> Void)?

    /// Translations by position, as `Claude.translate` gives them. One batch at a time.
    func translate(_ texts: [String], from: Lang, to: Lang, done: @escaping (Result<[Int: String], Error>) -> Void) {
        job = (texts, done)
        let s = Locale.Language(identifier: from.rawValue), t = Locale.Language(identifier: to.rawValue)
        if config?.source == s, config?.target == t { config?.invalidate() } else { config = .init(source: s, target: t) }
    }

    fileprivate func serve(_ session: TranslationSession) async {
        guard let job else { return }
        let r: Result<[Int: String], Error>
        do {
            // asks the user to download the languages when they are missing
            let out = try await session.translations(from: job.texts.enumerated().map { .init(sourceText: $0.element, clientIdentifier: String($0.offset)) })
            r = .success(out.reduce(into: [:]) { if let i = $1.clientIdentifier.flatMap({ Int($0) }) { $0[i] = $1.targetText } })
        } catch {
            if Task.isCancelled { return }      // the window was closed: served again when it is back
            Log.write("macOS translation: \(Log.code(error))")
            // closing the system's download window also ends here, with the download perhaps still running
            r = .failure((error as? CocoaError)?.code == .userCancelled ? NoLanguage() : AppError(L("macOS chưa dịch được. Hãy kiểm tra gói ngôn ngữ trong Cài đặt hệ thống → Cài đặt chung → Ngôn ngữ & Vùng → Ngôn ngữ dịch.")))
        }
        self.job = nil
        job.done(r)
    }

    /// What a line is written in: as detected from the sound, otherwise judged from its words.
    nonisolated static func source(_ l: Line) -> Lang {
        if let known = Lang(rawValue: l.lang), known != .auto { return known }
        let r = NLLanguageRecognizer()
        r.languageConstraints = [.vietnamese, .english, .spanish]
        r.processString(l.text)
        return r.dominantLanguage.flatMap { Lang(rawValue: $0.rawValue) } ?? .vi
    }
}

private struct Served: ViewModifier {
    @ObservedObject var a: AppleTranslate
    func body(content: Content) -> some View { content.translationTask(a.config) { await a.serve($0) } }
}
extension View { func appleTranslation(_ a: AppleTranslate) -> some View { modifier(Served(a: a)) } }
