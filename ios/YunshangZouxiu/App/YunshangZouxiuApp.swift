import SwiftUI

@main
struct YunshangZouxiuApp: App {
    /// 整次打开应用共用一份登录状态。关掉应用就清掉。
    @State private var session = GuestSession()
    /// 编辑资料保存的昵称。关掉应用就回到示例「林晚」。
    @State private var sessionNickname = SessionNickname()

    var body: some Scene {
        WindowGroup {
            RunwayHomeView()
                .environment(\.guestSession, session)
                .environment(\.sessionNickname, sessionNickname)
        }
    }
}
