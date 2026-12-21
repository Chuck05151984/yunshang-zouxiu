import Foundation
import Security

/// 登录成功后把手机号和会话令牌放进钥匙串，关掉应用后再打开仍保持登录。
enum GuestSessionStore {
    private static let service = "live.yunshang.zouxiu.session"
    private static let phoneAccount = "phone"
    private static let tokenAccount = "token"

    static func save(_ login: GuestLogin) {
        write(account: phoneAccount, value: login.phoneDigits)
        write(account: tokenAccount, value: login.token)
        GuestAuthToken.current = login.token
    }

    static func load() -> GuestLogin? {
        guard let phone = read(account: phoneAccount),
              let token = read(account: tokenAccount),
              !phone.isEmpty,
              !token.isEmpty else {
            GuestAuthToken.current = nil
            return nil
        }
        GuestAuthToken.current = token
        return GuestLogin(phoneDigits: phone, token: token)
    }

    static func clear() {
        delete(account: phoneAccount)
        delete(account: tokenAccount)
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
