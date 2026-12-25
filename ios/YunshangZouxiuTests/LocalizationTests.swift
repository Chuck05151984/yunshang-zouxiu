import XCTest
@testable import YunshangZouxiu

final class LocalizationTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "yunshang.language.tests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        LanguageStore.shared.resetToSystemDefault(preferredLanguages: ["zh-Hans"])
        super.tearDown()
    }

    func testEnglishSystemDefaultsToEnglish() {
        XCTAssertEqual(LanguageStore.defaultLanguage(preferredLanguages: ["en-US", "zh-Hans"]), .english)
        XCTAssertEqual(LanguageStore.defaultLanguage(preferredLanguages: ["en"]), .english)
    }

    func testChineseAndOtherSystemsDefaultToChinese() {
        XCTAssertEqual(LanguageStore.defaultLanguage(preferredLanguages: ["zh-Hans"]), .zhHans)
        XCTAssertEqual(LanguageStore.defaultLanguage(preferredLanguages: ["zh-Hant"]), .zhHans)
        XCTAssertEqual(LanguageStore.defaultLanguage(preferredLanguages: ["ja-JP"]), .zhHans)
        XCTAssertEqual(LanguageStore.defaultLanguage(preferredLanguages: []), .zhHans)
    }

    func testManualChoicePersistsAcrossReload() {
        let store = LanguageStore(defaults: defaults, preferredLanguages: ["zh-Hans"])
        XCTAssertFalse(store.hasManualChoice)
        XCTAssertEqual(store.language, .zhHans)

        store.select(.english)
        XCTAssertTrue(store.hasManualChoice)
        XCTAssertEqual(store.language, .english)

        let reloaded = LanguageStore(defaults: defaults, preferredLanguages: ["zh-Hans"])
        XCTAssertTrue(reloaded.hasManualChoice)
        XCTAssertEqual(reloaded.language, .english)
    }

    func testManualChineseOverridesEnglishSystem() {
        let store = LanguageStore(defaults: defaults, preferredLanguages: ["en-US"])
        XCTAssertEqual(store.language, .english)
        store.select(.zhHans)
        let reloaded = LanguageStore(defaults: defaults, preferredLanguages: ["en-US"])
        XCTAssertEqual(reloaded.language, .zhHans)
        XCTAssertTrue(reloaded.hasManualChoice)
    }

    func testEnglishCopyAndChineseFallback() {
        XCTAssertEqual(L10n.display("云裳走秀", language: .zhHans), "云裳走秀")
        XCTAssertEqual(L10n.display("云裳走秀", language: .english), "Yunshang Runway")
        XCTAssertEqual(L10n.display("唐制", language: .english), "Tang Style")
        XCTAssertEqual(L10n.display("横店", language: .english), "Hengdian")
        XCTAssertEqual(L10n.display("待确认", language: .english), "Pending confirmation")
        XCTAssertEqual(L10n.display("招募中", language: .english), "Recruiting")
        XCTAssertEqual(L10n.display("这是一段未知原文", language: .english), "这是一段未知原文")
        XCTAssertEqual(L10n.display("翠色临风", language: .english), "Jade Breeze")
        XCTAssertEqual(L10n.display("按住放慢 · 点击定格挑选", language: .english), "Hold to slow · Tap to pause & choose")
        XCTAssertEqual(L10n.display("按住放慢 · 点击定格挑选", language: .zhHans), "按住放慢 · 点击定格挑选")
        XCTAssertEqual(L10n.backend("已确认"), L10n.display("已确认"))
    }

    func testFormattedCopyAndDatePatterns() {
        LanguageStore.shared.select(.english)
        XCTAssertEqual(Lf("预约单 %@", "3"), "Looks 3")
        XCTAssertEqual(L10n.display("12 月 14 日", language: .english), "Dec 14")
        XCTAssertEqual(L10n.display("12月1日 – 12月31日", language: .english), "Dec 1 – Dec 31")
        XCTAssertEqual(L10n.display("云裳客0909", language: .english), "Yunshang Guest 0909")
        LanguageStore.shared.select(.zhHans)
        XCTAssertEqual(Lf("预约单 %@", "3"), "预约单 3")
    }

    func testBuddyCardCopyIsFullyEnglish() {
        XCTAssertEqual(
            L10n.display("12 月 21 日 · 早起清凉场 06:30", language: .english),
            "Dec 21 · Early Morning 06:30"
        )
        XCTAssertEqual(L10n.display("差 1 位搭子", language: .english), "1 spot left")
        XCTAssertEqual(L10n.display("差 2 位搭子", language: .english), "2 spots left")
        XCTAssertEqual(
            L10n.display("12 月 29 日 · 日落夜景场 14:00", language: .english),
            "Dec 29 · Sunset 14:00"
        )
        XCTAssertEqual(L10n.display("差 1 位搭子", language: .zhHans), "差 1 位搭子")
    }

    func testAppleSignInCopyIsLocalized() {
        XCTAssertEqual(L10n.display("通过 Apple 登录", language: .english), "Sign in with Apple")
        XCTAssertEqual(L10n.display("通过 Apple 登录", language: .zhHans), "通过 Apple 登录")
        XCTAssertEqual(L10n.display("暂时无法通过 Apple 登录", language: .english), "Could not sign in with Apple.")
        XCTAssertEqual(L10n.display("这个账号通过 Apple 登录，没有绑定手机号。", language: .english), "This account uses Sign in with Apple and has no phone number.")
        XCTAssertEqual(L10n.display("Apple 登录校验失败", language: .english), "Apple sign-in verification failed.")
    }

    func testDeleteAccountCopyIsLocalized() {
        XCTAssertEqual(L10n.display("账号已注销", language: .zhHans), "账号已注销")
        XCTAssertEqual(L10n.display("账号已注销", language: .english), "Account deleted")
        XCTAssertEqual(L10n.display("正在注销", language: .zhHans), "正在注销")
        XCTAssertEqual(L10n.display("正在注销", language: .english), "Deleting")
        XCTAssertEqual(L10n.display("暂时无法注销账号，请稍后再试", language: .zhHans), "暂时无法注销账号，请稍后再试")
        XCTAssertEqual(L10n.display("暂时无法注销账号，请稍后再试", language: .english), "Could not delete this account. Please try again later.")
    }
}
