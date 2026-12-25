import SwiftUI

@main
struct YunshangZouxiuApp: App {
    /// 整次打开应用共用一份登录状态。成功登录后从钥匙串恢复。
    @State private var session = GuestSession()
    /// 编辑资料保存的昵称。关掉应用就回到示例「林晚」。
    @State private var sessionNickname = SessionNickname()
    /// 收货地址的编辑、新增和删除。关掉应用就回到原来的两条示例。
    @State private var sessionShippingAddresses = SessionShippingAddresses()
    /// 应用内语言。客人手动切换后会记住，重启后仍生效。
    @State private var languageRuntime = LanguageRuntime.shared

    var body: some Scene {
        WindowGroup {
            RunwayHomeView()
                .environment(\.guestSession, session)
                .environment(\.sessionNickname, sessionNickname)
                .environment(\.sessionShippingAddresses, sessionShippingAddresses)
                .environment(\.languageRuntime, languageRuntime)
                .observesLanguage()
        }
    }
}
