import Foundation

/// 界面文案入口。中文模式原样返回；英文模式查表，查不到就显示原文。
func L(_ source: String) -> String {
    L10n.display(source)
}

/// 带参数的界面文案。模板用 `%@`、`%d`，中英文各自保留原来的语序。
func Lf(_ template: String, _ arguments: CVarArg...) -> String {
    L10n.format(template, arguments: arguments)
}

enum L10n {
    static func display(_ source: String) -> String {
        display(source, language: LanguageStore.shared.language)
    }

    static func display(_ source: String, language: AppLanguage) -> String {
        let trimmed = source
        guard !trimmed.isEmpty else { return source }
        if language == .zhHans {
            return source
        }
        if let exact = english[trimmed] {
            return exact
        }
        if let patterned = patternDisplay(trimmed) {
            return patterned
        }
        if let composed = composedDisplay(trimmed) {
            return composed
        }
        let replaced = replaceKnownTokens(trimmed)
        return replaced
    }

    /// 把句子里已知的中文词换成英文。长词优先，避免短词误伤。
    private static func replaceKnownTokens(_ source: String) -> String {
        var result = source
        let keys = english.keys.sorted { $0.count > $1.count }
        for key in keys where key.count >= 2 {
            if result.contains(key), let value = english[key], !value.isEmpty {
                result = result.replacingOccurrences(of: key, with: value)
            }
        }
        return result
    }

    static func format(_ template: String, arguments: [CVarArg]) -> String {
        format(template, arguments: arguments, language: LanguageStore.shared.language)
    }

    static func format(_ template: String, arguments: [CVarArg], language: AppLanguage) -> String {
        let localized = display(template, language: language)
        let formatted = String(format: localized, locale: Locale(identifier: "en_US_POSIX"), arguments: arguments)
        if language == .english {
            return display(formatted, language: language)
        }
        return formatted
    }

    /// 后端常见中文状态、分类和提示。未知文案回退原文。
    static func backend(_ source: String) -> String {
        display(source)
    }

    static var englishEntryCount: Int { english.count }

    static func englishValue(for chinese: String) -> String? {
        english[chinese]
    }

    private static let monthNames = [
        1: "Jan", 2: "Feb", 3: "Mar", 4: "Apr", 5: "May", 6: "Jun",
        7: "Jul", 8: "Aug", 9: "Sep", 10: "Oct", 11: "Nov", 12: "Dec"
    ]

    private static func patternDisplay(_ source: String) -> String? {
        if source.hasPrefix("云裳客") {
            let tail = String(source.dropFirst(3))
            return tail.isEmpty ? "Yunshang Guest" : "Yunshang Guest \(tail)"
        }

        if let date = spacedDate(source) {
            return date
        }
        if let date = compactDate(source) {
            return date
        }
        if let range = membershipRange(source) {
            return range
        }
        if source.hasSuffix("个地址"), let count = Int(source.dropLast(3).trimmingCharacters(in: .whitespaces)) {
            return count == 1 ? "1 address" : "\(count) addresses"
        }
        if source.hasSuffix(" 张"), let count = Int(source.dropLast(2).trimmingCharacters(in: .whitespaces)) {
            return count == 1 ? "1 photo" : "\(count) photos"
        }
        if source.hasSuffix(" 段"), let count = Int(source.dropLast(2).trimmingCharacters(in: .whitespaces)) {
            return count == 1 ? "1 clip" : "\(count) clips"
        }
        return nil
    }

    private static func composedDisplay(_ source: String) -> String? {
        let separators = [" · ", "、", "，", "。", "\n", " / "]
        for separator in separators {
            guard source.contains(separator) else { continue }
            let parts = source.components(separatedBy: separator)
            guard parts.count >= 2 else { continue }
            let mapped = parts.map { part -> String in
                let piece = part.trimmingCharacters(in: .whitespaces)
                if piece.isEmpty { return part }
                let translated = display(piece, language: .english)
                return translated
            }
            if mapped != parts {
                let joiner: String
                switch separator {
                case "、", "，":
                    joiner = ", "
                case "。":
                    joiner = ". "
                default:
                    joiner = separator
                }
                return mapped.joined(separator: joiner)
            }
        }
        return nil
    }

    /// 「12 月 14 日」
    private static func spacedDate(_ source: String) -> String? {
        let parts = source.split(separator: " ")
        guard parts.count == 4, parts[1] == "月", parts[3] == "日",
              let month = Int(parts[0]), let day = Int(parts[2]),
              let name = monthNames[month] else {
            return nil
        }
        return "\(name) \(day)"
    }

    /// 「12月1日」
    private static func compactDate(_ source: String) -> String? {
        guard source.hasSuffix("日"), let mark = source.firstIndex(of: "月") else { return nil }
        let monthText = source[..<mark]
        let dayText = source[source.index(after: mark)..<source.index(before: source.endIndex)]
        guard let month = Int(monthText), let day = Int(dayText), let name = monthNames[month] else {
            return nil
        }
        return "\(name) \(day)"
    }

    /// 「12月1日 – 12月31日」
    private static func membershipRange(_ source: String) -> String? {
        let separators = [" \u{2013} ", " – ", " - "]
        for separator in separators {
            let parts = source.components(separatedBy: separator)
            guard parts.count == 2,
                  let start = compactDate(parts[0]) ?? spacedDate(parts[0]),
                  let end = compactDate(parts[1]) ?? spacedDate(parts[1]) else {
                continue
            }
            return "\(start) – \(end)"
        }
        return nil
    }
}
