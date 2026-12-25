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
        XCTAssertEqual(AppleSignInButtonCopy.title(language: .english), "Sign in with Apple")
        XCTAssertEqual(AppleSignInButtonCopy.title(language: .zhHans), "通过 Apple 登录")
        XCTAssertEqual(L10n.display("暂时无法通过 Apple 登录", language: .english), "Could not sign in with Apple.")
        XCTAssertEqual(L10n.display("这个账号通过 Apple 登录，没有绑定手机号。", language: .english), "This account uses Sign in with Apple and has no phone number.")
        XCTAssertEqual(L10n.display("Apple 登录校验失败", language: .english), "Apple sign-in verification failed.")
        XCTAssertEqual(L10n.display("Apple 登录凭证无效", language: .english), "The Apple sign-in credential is invalid.")
        XCTAssertEqual(L10n.display("未绑定手机号", language: .english), "No phone number")
        XCTAssertEqual(AppLanguage.english.calendarLocaleIdentifier, "en_US")
        XCTAssertEqual(AppLanguage.zhHans.calendarLocaleIdentifier, "zh_CN")
    }

    func testDeleteAccountCopyIsLocalized() {
        XCTAssertEqual(L10n.display("账号已注销", language: .zhHans), "账号已注销")
        XCTAssertEqual(L10n.display("账号已注销", language: .english), "Account deleted")
        XCTAssertEqual(L10n.display("正在注销", language: .zhHans), "正在注销")
        XCTAssertEqual(L10n.display("正在注销", language: .english), "Deleting")
        XCTAssertEqual(L10n.display("暂时无法注销账号，请稍后再试", language: .zhHans), "暂时无法注销账号，请稍后再试")
        XCTAssertEqual(L10n.display("暂时无法注销账号，请稍后再试", language: .english), "Could not delete this account. Please try again later.")
        XCTAssertEqual(L10n.display("确认注销账号", language: .english), "Delete this account?")
        XCTAssertEqual(L10n.display("确认注销", language: .english), "Delete account")
        XCTAssertEqual(L10n.display("注销账号", language: .zhHans), "注销账号")
        XCTAssertEqual(
            L10n.display("注销会删除服务器上的账号和登录状态。如果使用了通过 Apple 登录，还会撤销本应用的授权。本机上这个账号的资料也会被清除，且不能恢复。", language: .zhHans),
            "注销会删除服务器上的账号和登录状态。如果使用了通过 Apple 登录，还会撤销本应用的授权。本机上这个账号的资料也会被清除，且不能恢复。"
        )
        XCTAssertEqual(
            L10n.display("注销会删除服务器上的账号和登录状态。如果使用了通过 Apple 登录，还会撤销本应用的授权。本机上这个账号的资料也会被清除，且不能恢复。", language: .english),
            "Deleting this account removes your account and sign-in state on the server, and revokes Sign in with Apple if you used it. Local data for this account on this device is also cleared. This cannot be undone."
        )
    }

    func testRecentFeatureChromeIsLocalized() {
        XCTAssertEqual(L10n.display("合作地点", language: .english), "Partner venues")
        XCTAssertEqual(L10n.display("这一城暂时没有合作地点", language: .english), "No partner venues in this city yet.")
        XCTAssertEqual(L10n.display("合作地点暂时没有加载出来", language: .english), "Partner venues could not be loaded.")
        XCTAssertEqual(L10n.display("这个地点暂时没有加载出来", language: .english), "This venue could not be loaded.")
        XCTAssertEqual(L10n.format("可选取景点：%@", arguments: ["西湖"], language: .english), "Viewpoints: 西湖")
        XCTAssertEqual(L10n.format("可选取景点：%@", arguments: ["西湖"], language: .zhHans), "可选取景点：西湖")
        XCTAssertEqual(L10n.display("送到酒店：支持", language: .english), "Hotel delivery: available")
        XCTAssertEqual(L10n.display("拼拍价明细", language: .english), "Group price details")
        XCTAssertEqual(L10n.display("单人原价", language: .english), "Solo price")
        XCTAssertEqual(L10n.display("拼拍单人价", language: .english), "Group price per person")
        XCTAssertEqual(L10n.display("每人立省", language: .english), "Each person saves")
        XCTAssertEqual(L10n.display("已加入成员", language: .english), "Members")
        XCTAssertEqual(L10n.display("妆造工作室", language: .english), "Styling studio")
        XCTAssertEqual(L10n.display("工作室地址", language: .english), "Studio address")
        XCTAssertEqual(L10n.display("建议到达时间", language: .english), "Suggested arrival")
        XCTAssertEqual(L10n.display("加项合计", language: .english), "Add-ons total")
        XCTAssertEqual(L10n.display("验证码已发送。5 分钟内有效", language: .english), "Verification code sent. Valid for 5 minutes")
        XCTAssertEqual(L10n.display("当前是测试模式，验证码 123456", language: .english), "Test mode. Code 123456")
        XCTAssertEqual(L10n.display("请先获取验证码", language: .english), "Please request a verification code first.")
        XCTAssertEqual(L10n.display("没有这个合作地点", language: .english), "This partner venue could not be found.")
        XCTAssertEqual(L10n.display("拼拍价明细", language: .zhHans), "拼拍价明细")
        XCTAssertEqual(L10n.display("妆造工作室", language: .zhHans), "妆造工作室")
        XCTAssertEqual(L10n.display("合作地点", language: .zhHans), "合作地点")
    }
}
