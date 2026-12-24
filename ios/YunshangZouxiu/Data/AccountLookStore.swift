import Foundation

/// 按登录账号编号隔离保存试妆和走秀。手机号账号的编号仍是手机号，旧数据可以继续读到。
/// 苹果账号使用不依赖手机号的账号编号。未登录或新账号默认是空列表。
final class AccountLookStore {
    static let shared = AccountLookStore()

    private let defaults: UserDefaults
    private let keyPrefix = "yunshang.accountLooks."

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func tryOns(phone: String?) -> [SavedTryOn] {
        archive(phone: phone).tryOns
    }

    func runways(phone: String?) -> [SavedRunway] {
        archive(phone: phone).runways
    }

    func looks(phone: String?) -> MySavedLooks {
        let savedTryOns = tryOns(phone: phone)
        let savedRunways = runways(phone: phone)
        return MySavedLooks(
            tryOns: savedTryOns.map {
                ProfileThumbnail(id: $0.id, caption: $0.title, imageName: $0.imageName)
            },
            runways: savedRunways.map {
                ProfileThumbnail(id: $0.id, caption: $0.title, imageName: $0.imageName)
            }
        )
    }

    @discardableResult
    func saveTryOn(phone: String?, item: SavedTryOn) -> Bool {
        guard let phone = normalized(phone) else { return false }
        var current = archive(phone: phone)
        current.tryOns.removeAll { $0.id == item.id }
        current.tryOns.insert(item, at: 0)
        write(current, phone: phone)
        return true
    }

    @discardableResult
    func saveRunway(phone: String?, item: SavedRunway) -> Bool {
        guard let phone = normalized(phone) else { return false }
        var current = archive(phone: phone)
        current.runways.removeAll { $0.id == item.id }
        current.runways.insert(item, at: 0)
        write(current, phone: phone)
        return true
    }

    @discardableResult
    func deleteTryOn(phone: String?, id: String) -> Bool {
        guard let phone = normalized(phone) else { return false }
        var current = archive(phone: phone)
        let before = current.tryOns.count
        current.tryOns.removeAll { $0.id == id }
        write(current, phone: phone)
        return current.tryOns.count != before
    }

    @discardableResult
    func deleteRunway(phone: String?, id: String) -> Bool {
        guard let phone = normalized(phone) else { return false }
        var current = archive(phone: phone)
        let before = current.runways.count
        current.runways.removeAll { $0.id == id }
        write(current, phone: phone)
        return current.runways.count != before
    }

    func clear(phone: String?) {
        guard let phone = normalized(phone) else { return }
        defaults.removeObject(forKey: storageKey(phone))
    }

    private func archive(phone: String?) -> AccountLookArchive {
        guard let phone = normalized(phone),
              let data = defaults.data(forKey: storageKey(phone)),
              let decoded = try? JSONDecoder().decode(AccountLookArchive.self, from: data) else {
            return AccountLookArchive(tryOns: [], runways: [])
        }
        return decoded
    }

    private func write(_ archive: AccountLookArchive, phone: String) {
        guard let data = try? JSONEncoder().encode(archive) else { return }
        defaults.set(data, forKey: storageKey(phone))
    }

    private func storageKey(_ phone: String) -> String {
        keyPrefix + phone
    }

    private func normalized(_ phone: String?) -> String? {
        let trimmed = (phone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct AccountLookArchive: Codable {
    var tryOns: [SavedTryOn]
    var runways: [SavedRunway]
}
