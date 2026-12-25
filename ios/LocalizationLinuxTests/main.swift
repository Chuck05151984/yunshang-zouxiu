import Foundation

@main
struct LocalizationLinuxTests {
    static func main() {
        var failed = 0
        failed += check("英文系统默认英文", testEnglishSystemDefaultsToEnglish)
        failed += check("中文及其他系统默认中文", testChineseAndOtherSystemsDefaultToChinese)
        failed += check("手动切换后持久化", testManualChoicePersistsAcrossReload)
        failed += check("手动选中文可覆盖英文系统", testManualChineseOverridesEnglishSystem)
        failed += check("关键文案中英文读取与未知回退", testEnglishCopyAndChineseFallback)
        failed += check("格式化文案与日期映射", testFormattedCopyAndDatePatterns)
        failed += check("中文模式不改写接口用原文", testChineseModeKeepsSourceCopy)
        failed += check("日期场次和剩余名额完整英文化", testBuddyCardCopyIsFullyEnglish)
        failed += check("苹果登录文案中英文", testAppleSignInCopyIsLocalized)
        failed += check("注销账号文案中英文", testDeleteAccountCopyIsLocalized)
        failed += check("合作地点和近期页面文案", testRecentFeatureChromeIsLocalized)
        if failed == 0 {
            print("全部通过：11 项")
        } else {
            print("失败 \(failed) 项")
            exit(1)
        }
    }

    static func check(_ name: String, _ body: () -> Bool) -> Int {
        if body() {
            print("通过：\(name)")
            return 0
        }
        print("失败：\(name)")
        return 1
    }

    static func makeStore(preferred: [String]) -> (UserDefaults, LanguageStore, String) {
        let suite = "yunshang.language.linux.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, LanguageStore(defaults: defaults, preferredLanguages: preferred), suite)
    }

    static func testEnglishSystemDefaultsToEnglish() -> Bool {
        LanguageStore.defaultLanguage(preferredLanguages: ["en-US", "zh-Hans"]) == .english
            && LanguageStore.defaultLanguage(preferredLanguages: ["en"]) == .english
    }

    static func testChineseAndOtherSystemsDefaultToChinese() -> Bool {
        LanguageStore.defaultLanguage(preferredLanguages: ["zh-Hans"]) == .zhHans
            && LanguageStore.defaultLanguage(preferredLanguages: ["zh-Hant"]) == .zhHans
            && LanguageStore.defaultLanguage(preferredLanguages: ["ja-JP"]) == .zhHans
            && LanguageStore.defaultLanguage(preferredLanguages: []) == .zhHans
    }

    static func testManualChoicePersistsAcrossReload() -> Bool {
        let (defaults, store, suite) = makeStore(preferred: ["zh-Hans"])
        defer { defaults.removePersistentDomain(forName: suite) }
        guard store.hasManualChoice == false, store.language == .zhHans else { return false }
        store.select(.english)
        let reloaded = LanguageStore(defaults: defaults, preferredLanguages: ["zh-Hans"])
        return store.hasManualChoice && store.language == .english
            && reloaded.hasManualChoice && reloaded.language == .english
    }

    static func testManualChineseOverridesEnglishSystem() -> Bool {
        let (defaults, store, suite) = makeStore(preferred: ["en-US"])
        defer { defaults.removePersistentDomain(forName: suite) }
        guard store.language == .english else { return false }
        store.select(.zhHans)
        let reloaded = LanguageStore(defaults: defaults, preferredLanguages: ["en-US"])
        return reloaded.language == .zhHans && reloaded.hasManualChoice
    }

    static func testEnglishCopyAndChineseFallback() -> Bool {
        L10n.display("云裳走秀", language: .zhHans) == "云裳走秀"
            && L10n.display("云裳走秀", language: .english) == "Yunshang Runway"
            && L10n.display("唐制", language: .english) == "Tang Style"
            && L10n.display("横店", language: .english) == "Hengdian"
            && L10n.display("待确认", language: .english) == "Pending confirmation"
            && L10n.display("招募中", language: .english) == "Recruiting"
            && L10n.display("这是一段未知原文", language: .english) == "这是一段未知原文"
            && L10n.display("翠色临风", language: .english) == "Jade Breeze"
            && L10n.display("按住放慢 · 点击定格挑选", language: .english) == "Hold to slow · Tap to pause & choose"
            && L10n.display("按住放慢 · 点击定格挑选", language: .zhHans) == "按住放慢 · 点击定格挑选"
    }

    static func testFormattedCopyAndDatePatterns() -> Bool {
        LanguageStore.shared.select(.english)
        let englishLooks = L10n.format("预约单 %@", arguments: ["3"], language: .english)
        let englishDate = L10n.display("12 月 14 日", language: .english)
        let englishRange = L10n.display("12月1日 – 12月31日", language: .english)
        let englishGuest = L10n.display("云裳客0909", language: .english)
        LanguageStore.shared.select(.zhHans)
        let chineseLooks = L10n.format("预约单 %@", arguments: ["3"], language: .zhHans)
        return englishLooks == "Looks 3"
            && englishDate == "Dec 14"
            && englishRange == "Dec 1 – Dec 31"
            && englishGuest == "Yunshang Guest 0909"
            && chineseLooks == "预约单 3"
    }

    static func testChineseModeKeepsSourceCopy() -> Bool {
        L10n.display("唐制", language: .zhHans) == "唐制"
            && L10n.display("招募中", language: .zhHans) == "招募中"
            && L10n.display("秦王宫", language: .zhHans) == "秦王宫"
            && L10n.display("全部", language: .zhHans) == "全部"
    }

    static func testBuddyCardCopyIsFullyEnglish() -> Bool {
        let dateSession = L10n.display("12 月 21 日 · 早起清凉场 06:30", language: .english)
        let remain = L10n.display("差 1 位搭子", language: .english)
        let remainMany = L10n.display("差 2 位搭子", language: .english)
        let sunset = L10n.display("12 月 29 日 · 日落夜景场 14:00", language: .english)
        return dateSession == "Dec 21 · Early Morning 06:30"
            && remain == "1 spot left"
            && remainMany == "2 spots left"
            && sunset == "Dec 29 · Sunset 14:00"
            && !dateSession.contains("月")
            && !remain.contains("搭")
            && L10n.display("差 1 位搭子", language: .zhHans) == "差 1 位搭子"
    }

    static func testAppleSignInCopyIsLocalized() -> Bool {
        L10n.display("通过 Apple 登录", language: .english) == "Sign in with Apple"
            && L10n.display("通过 Apple 登录", language: .zhHans) == "通过 Apple 登录"
            && AppleSignInButtonCopy.title(language: .english) == "Sign in with Apple"
            && AppleSignInButtonCopy.title(language: .zhHans) == "通过 Apple 登录"
            && L10n.display("暂时无法通过 Apple 登录", language: .english) == "Could not sign in with Apple."
            && L10n.display("这个账号通过 Apple 登录，没有绑定手机号。", language: .english) == "This account uses Sign in with Apple and has no phone number."
            && L10n.display("Apple 登录校验失败", language: .english) == "Apple sign-in verification failed."
            && L10n.display("Apple 登录凭证无效", language: .english) == "The Apple sign-in credential is invalid."
            && L10n.display("未绑定手机号", language: .english) == "No phone number"
            && AppLanguage.english.calendarLocaleIdentifier == "en_US"
            && AppLanguage.zhHans.calendarLocaleIdentifier == "zh_CN"
    }

    static func testDeleteAccountCopyIsLocalized() -> Bool {
        L10n.display("账号已注销", language: .zhHans) == "账号已注销"
            && L10n.display("账号已注销", language: .english) == "Account deleted"
            && L10n.display("正在注销", language: .zhHans) == "正在注销"
            && L10n.display("正在注销", language: .english) == "Deleting"
            && L10n.display("暂时无法注销账号，请稍后再试", language: .zhHans) == "暂时无法注销账号，请稍后再试"
            && L10n.display("暂时无法注销账号，请稍后再试", language: .english) == "Could not delete this account. Please try again later."
            && L10n.display("确认注销账号", language: .english) == "Delete this account?"
            && L10n.display("确认注销", language: .english) == "Delete account"
            && L10n.display("注销账号", language: .zhHans) == "注销账号"
            && L10n.display("注销会删除服务器上的账号和登录状态。如果使用了通过 Apple 登录，还会撤销本应用的授权。本机上这个账号的资料也会被清除，且不能恢复。", language: .zhHans) == "注销会删除服务器上的账号和登录状态。如果使用了通过 Apple 登录，还会撤销本应用的授权。本机上这个账号的资料也会被清除，且不能恢复。"
            && L10n.display("注销会删除服务器上的账号和登录状态。如果使用了通过 Apple 登录，还会撤销本应用的授权。本机上这个账号的资料也会被清除，且不能恢复。", language: .english) == "Deleting this account removes your account and sign-in state on the server, and revokes Sign in with Apple if you used it. Local data for this account on this device is also cleared. This cannot be undone."
    }

    static func testRecentFeatureChromeIsLocalized() -> Bool {
        L10n.display("合作地点", language: .english) == "Partner venues"
            && L10n.display("这一城暂时没有合作地点", language: .english) == "No partner venues in this city yet."
            && L10n.display("合作地点暂时没有加载出来", language: .english) == "Partner venues could not be loaded."
            && L10n.display("这个地点暂时没有加载出来", language: .english) == "This venue could not be loaded."
            && L10n.format("可选取景点：%@", arguments: ["西湖"], language: .english) == "Viewpoints: 西湖"
            && L10n.format("可选取景点：%@", arguments: ["西湖"], language: .zhHans) == "可选取景点：西湖"
            && L10n.display("送到酒店：支持", language: .english) == "Hotel delivery: available"
            && L10n.display("拼拍价明细", language: .english) == "Group price details"
            && L10n.display("单人原价", language: .english) == "Solo price"
            && L10n.display("拼拍单人价", language: .english) == "Group price per person"
            && L10n.display("每人立省", language: .english) == "Each person saves"
            && L10n.display("已加入成员", language: .english) == "Members"
            && L10n.display("妆造工作室", language: .english) == "Styling studio"
            && L10n.display("工作室地址", language: .english) == "Studio address"
            && L10n.display("建议到达时间", language: .english) == "Suggested arrival"
            && L10n.display("加项合计", language: .english) == "Add-ons total"
            && L10n.display("验证码已发送。5 分钟内有效", language: .english) == "Verification code sent. Valid for 5 minutes"
            && L10n.display("当前是测试模式，验证码 123456", language: .english) == "Test mode. Code 123456"
            && L10n.display("请先获取验证码", language: .english) == "Please request a verification code first."
            && L10n.display("没有这个合作地点", language: .english) == "This partner venue could not be found."
            && L10n.display("拼拍价明细", language: .zhHans) == "拼拍价明细"
            && L10n.display("妆造工作室", language: .zhHans) == "妆造工作室"
            && L10n.display("合作地点", language: .zhHans) == "合作地点"
    }
}
