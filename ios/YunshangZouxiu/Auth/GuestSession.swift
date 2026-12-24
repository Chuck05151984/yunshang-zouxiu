import Observation
import SwiftUI

/// 登录状态。成功后把手机号、会话令牌和昵称写入钥匙串，关掉应用后再打开仍保持登录。
/// 页面用它判断要不要再打开登录页。
@Observable
final class GuestSession {
    /// 登录成功后留下的凭证。未登录时是空的。
    private(set) var login: GuestLogin?

    /// 客人点过「确认注销」之后是 true。
    /// 「我的」在未登录时一律显示未登录态，不再假装成示例用户。
    /// 再次登录成功后变回 false。
    private(set) var didDeleteAccount = false

    init() {
        login = GuestSessionStore.load()
    }

    var isLoggedIn: Bool {
        login != nil
    }

    var nickname: String {
        login?.nickname ?? ""
    }

    var phoneDigits: String {
        login?.phoneDigits ?? ""
    }

    /// 按账号隔离本地资料时用的编号。手机号账号仍等于手机号。
    var accountID: String {
        login?.accountID ?? ""
    }

    var maskedPhone: String {
        login?.maskedPhone ?? ""
    }

    func signIn(_ login: GuestLogin) {
        self.login = login
        didDeleteAccount = false
        GuestSessionStore.save(login)
    }

    func applyProfile(nickname: String, maskedPhone: String, phoneDigits: String? = nil) {
        guard let current = login else { return }
        let phone = (phoneDigits?.isEmpty == false) ? phoneDigits! : current.phoneDigits
        let updated = GuestLogin(
            phoneDigits: phone,
            token: current.token,
            nickname: nickname,
            maskedPhone: maskedPhone,
            accountID: current.accountID
        )
        login = updated
        GuestSessionStore.save(updated)
    }

    func updateNickname(_ nickname: String) {
        guard let current = login else { return }
        applyProfile(nickname: nickname, maskedPhone: current.maskedPhone, phoneDigits: current.phoneDigits)
    }

    /// 退出登录。清掉钥匙串里的手机号、令牌和昵称。
    func signOut() {
        login = nil
        GuestSessionStore.clear()
    }

    /// 确认注销。清掉登录凭证，并记下这次已经注销。
    /// 昵称、地址、会员、已提交的预约和预约单由「我的」一起清。
    func deleteAccount() {
        if let account = login?.accountID, !account.isEmpty {
            BuddyMembershipStore.clear(phone: account)
            AccountLookStore.shared.clear(phone: account)
        }
        login = nil
        didDeleteAccount = true
        GuestSessionStore.clear()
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

    /// 17557280909 显示成「175****0909」。
    static func masked(_ digits: String) -> String {
        guard digits.count == 11 else { return digits }
        return "\(digits.prefix(3))****\(digits.suffix(4))"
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
