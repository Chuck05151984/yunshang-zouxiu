import SwiftUI

@main
struct YunshangZouxiuApp: App {
    /// 整次打开应用共用一份登录状态。关掉应用就清掉。
    @State private var session = GuestSession()

    var body: some Scene {
        WindowGroup {
            RunwayHomeView()
                .environment(\.guestSession, session)
        }
    }
}
