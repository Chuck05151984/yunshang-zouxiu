import Observation
import SwiftUI

/// 这次打开应用期间的登录状态。第一版只记在内存里，关掉应用就要重新登录。
/// 不接服务端。凭证是示例，页面用它判断要不要再打开登录页。
@Observable
final class GuestSession {
    /// 登录成功后留下的凭证。未登录时是空的。
    private(set) var login: GuestLogin?

    var isLoggedIn: Bool {
        login != nil
    }

    func signIn(_ login: GuestLogin) {
        self.login = login
    }
}

private struct GuestSessionKey: EnvironmentKey {
    static let defaultValue = GuestSession()
}

extension EnvironmentValues {
    var guestSession: GuestSession {
        get { self[GuestSessionKey.self] }
        set { self[GuestSessionKey.self] = newValue }
    }
}

/// 登录页盖在原来的页面上时，要记住登录成功后继续做什么。
struct PendingLogin: Identifiable {
    let id = UUID()
    /// 登录成功后接着做。没有登录就返回时不调用。
    let resume: () -> Void
}

enum LoginGate {
    /// 已经登录就直接做。没有登录就先打开登录页，成功后再做。
    @MainActor
    static func enter(
        session: GuestSession,
        pending: Binding<PendingLogin?>,
        action: @escaping () -> Void
    ) {
        if session.isLoggedIn {
            action()
        } else {
            pending.wrappedValue = PendingLogin(resume: action)
        }
    }
}

enum MainlandMobile {
    /// 只留下数字，最多 11 位。空格和横线都去掉。
    static func digits(from raw: String) -> String {
        String(raw.filter(\.isNumber).prefix(11))
    }

    /// 第一版按大陆手机号：11 位，并且以 1 开头。
    static func isValid(_ digits: String) -> Bool {
        digits.count == 11 && digits.hasPrefix("1")
    }

    /// 13800002610 显示成「138 0000 2610」。
    static func grouped(_ digits: String) -> String {
        let characters = Array(digits)
        let sizes = [3, 4, 4]
        var groups: [String] = []
        var offset = 0
        for size in sizes where offset < characters.count {
            let end = min(offset + size, characters.count)
            groups.append(String(characters[offset ..< end]))
            offset = end
        }
        if offset < characters.count {
            groups.append(String(characters[offset...]))
        }
        return groups.joined(separator: " ")
    }
}
