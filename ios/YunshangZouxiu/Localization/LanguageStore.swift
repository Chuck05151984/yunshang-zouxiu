import Foundation

/// 应用内语言。接口参数仍用原来的中文枚举，这里只决定界面怎么显示。
enum AppLanguage: String, Equatable, CaseIterable {
    case zhHans = "zh-Hans"
    case english = "en"

    /// 首页一键切换时，按钮上显示要切过去的语言。
    var toggleLabel: String {
        self == .english ? "中" : "EN"
    }

    var localeIdentifier: String {
        rawValue
    }

    /// 日历控件用的地区。中文界面保持原来的中文年月日，英文界面用英文月份。
    var calendarLocaleIdentifier: String {
        self == .english ? "en_US" : "zh_CN"
    }
}

/// 记住客人选过的语言。没选过时，按系统首选语言匹配。
final class LanguageStore {
    static let shared = LanguageStore()
    static let languageKey = "yunshang.language"
    static let manualKey = "yunshang.language.manual"

    private let defaults: UserDefaults
    private(set) var language: AppLanguage
    private(set) var hasManualChoice: Bool

    init(
        defaults: UserDefaults = .standard,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) {
        self.defaults = defaults
        if defaults.bool(forKey: Self.manualKey),
           let raw = defaults.string(forKey: Self.languageKey),
           let saved = AppLanguage(rawValue: raw) {
            language = saved
            hasManualChoice = true
        } else {
            language = Self.defaultLanguage(preferredLanguages: preferredLanguages)
            hasManualChoice = false
        }
    }

    /// 英文系统默认英文；中文及其他系统默认中文。
    static func defaultLanguage(preferredLanguages: [String]) -> AppLanguage {
        let first = preferredLanguages.first?.lowercased() ?? "zh-hans"
        if first.hasPrefix("en") {
            return .english
        }
        return .zhHans
    }

    func select(_ language: AppLanguage) {
        self.language = language
        hasManualChoice = true
        defaults.set(language.rawValue, forKey: Self.languageKey)
        defaults.set(true, forKey: Self.manualKey)
    }

    func toggle() {
        select(language == .english ? .zhHans : .english)
    }

    /// 测试用：清掉手动选择，重新按系统语言判断。
    func resetToSystemDefault(preferredLanguages: [String]) {
        defaults.removeObject(forKey: Self.languageKey)
        defaults.removeObject(forKey: Self.manualKey)
        hasManualChoice = false
        language = Self.defaultLanguage(preferredLanguages: preferredLanguages)
    }
}
