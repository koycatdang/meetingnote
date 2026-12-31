import Foundation

/// The interface is written in Vietnamese; app/en.lproj has the English. tests/strings.py checks that none is missing.
func L(_ s: String.LocalizationValue) -> String { String(localized: s) }

/// Speakers are stored under these three Vietnamese names in every language, until the user gives them others.
func speakerName(_ s: String) -> String {
    switch s {
    case "Tôi": L("Tôi")
    case "Người khác": L("Người khác")
    case "Ghi âm": L("Ghi âm")
    default: s
    }
}

/// Headings of the summary, which English has in the plural.
enum Heading {
    static var decisions: String { L("Quyết định:").dropColon }
    static var actions: String { L("Việc cần làm:").dropColon }
}
private extension String { var dropColon: String { hasSuffix(":") ? String(dropLast()) : self } }
