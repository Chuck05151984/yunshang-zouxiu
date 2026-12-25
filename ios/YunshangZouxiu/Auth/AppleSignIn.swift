import CryptoKit
import Foundation

/// Sign in with Apple 用的随机数。发给苹果的是 SHA-256 十六进制，服务端再用原文核对。
enum AppleSignInNonce {
    static func random(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        result.reserveCapacity(length)
        for _ in 0 ..< length {
            result.append(charset.randomElement() ?? "a")
        }
        return result
    }

    static func sha256(_ raw: String) -> String {
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func displayName(from components: PersonNameComponents?) -> String {
        guard let components else { return "" }
        let formatter = PersonNameComponentsFormatter()
        formatter.style = .default
        return formatter.string(from: components).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

