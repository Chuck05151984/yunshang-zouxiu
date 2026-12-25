import Foundation
import Security

/// 登录成功后把账号编号、手机号、会话令牌和昵称放进钥匙串，关掉应用后再打开仍保持登录。
/// 苹果账号可以没有手机号，这时只靠账号编号识别。
enum GuestSessionStore {
    private static let service = "live.yunshang.zouxiu.session"
    private static let accountIDAccount = "accountID"
    private static let phoneAccount = "phone"
    private static let tokenAccount = "token"
    private static let nicknameAccount = "nickname"
    private static let maskedPhoneAccount = "maskedPhone"

    static func save(_ login: GuestLogin) {
        write(account: accountIDAccount, value: login.accountID)
        write(account: phoneAccount, value: login.phoneDigits)
        write(account: tokenAccount, value: login.token)
        write(account: nicknameAccount, value: login.nickname)
        write(account: maskedPhoneAccount, value: login.maskedPhone)
        GuestAuthToken.current = login.token
    }

    static func load() -> GuestLogin? {
        guard let token = read(account: tokenAccount), !token.isEmpty else {
            GuestAuthToken.current = nil
            return nil
        }
        let phone = read(account: phoneAccount) ?? ""
        let storedAccount = read(account: accountIDAccount) ?? ""
        let accountID = storedAccount.isEmpty ? phone : storedAccount
        guard !accountID.isEmpty else {
            GuestAuthToken.current = nil
            return nil
        }
        GuestAuthToken.current = token
        return GuestLogin(
            phoneDigits: phone,
            token: token,
            nickname: read(account: nicknameAccount),
            maskedPhone: read(account: maskedPhoneAccount),
            accountID: accountID
        )
    }

    static func clear() {
        delete(account: accountIDAccount)
        delete(account: phoneAccount)
        delete(account: tokenAccount)
        delete(account: nicknameAccount)
        delete(account: maskedPhoneAccount)
        GuestAuthToken.current = nil
    }

    private static func write(account: String, value: String) {
        delete(account: account)
        let payload = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: payload,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// 网络层读取当前登录会话。未登录时为空。
enum GuestAuthToken {
    static var current: String?
}
