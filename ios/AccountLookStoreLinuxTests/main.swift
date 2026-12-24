import Foundation

@main
struct AccountLookStoreLinuxTests {
    static func main() {
        var failed = 0
        failed += check("新账号和未登录默认为空", testNewAccountAndLoggedOutStartEmpty)
        failed += check("按账号隔离并持久化", testAccountsAreIsolatedAndPersist)
        failed += check("切换账号只看到自己的记录", testSwitchAccountShowsOnlyThatAccount)
        failed += check("删除只影响当前账号", testDeleteRemovesOnlyCurrentAccountItem)
        failed += check("退出登录后页面读空，原账号数据仍在", testLogoutDoesNotErasePersistedAccountData)
        failed += check("注销只清理该账号", testDeleteAccountClearsOnlyThatAccount)
        failed += check("未登录不能写入", testSaveWithoutPhoneIsRejected)
        failed += check("苹果账号和手机号账号隔离", testAppleAccountIDIsIsolatedFromPhoneAccounts)
        if failed == 0 {
            print("全部通过：8 项")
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

    static func makeStore() -> (UserDefaults, AccountLookStore, String) {
        let suite = "yunshang.accountLooks.linux.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, AccountLookStore(defaults: defaults), suite)
    }

    static func testNewAccountAndLoggedOutStartEmpty() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        return store.tryOns(phone: "15167912098").isEmpty
            && store.runways(phone: "15167912098").isEmpty
            && store.tryOns(phone: nil).isEmpty
            && store.runways(phone: "").isEmpty
            && store.looks(phone: nil).tryOns.isEmpty
            && store.looks(phone: nil).runways.isEmpty
    }

    static func testAccountsAreIsolatedAndPersist() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = SavedTryOn(id: "try-a", title: "宋制 · 清雅", imageName: "look-02", cropX: 0.5, cropY: 0.18)
        let second = SavedRunway(id: "run-b", title: "仪式礼服", subtitle: "示例效果", imageName: "look-06", cropX: 0.5, cropY: 0.3)
        guard store.saveTryOn(phone: "15167912098", item: first),
              store.saveRunway(phone: "13800138000", item: second) else { return false }
        let reloaded = AccountLookStore(defaults: defaults)
        return store.tryOns(phone: "15167912098").map(\.id) == ["try-a"]
            && store.runways(phone: "15167912098").isEmpty
            && store.tryOns(phone: "13800138000").isEmpty
            && store.runways(phone: "13800138000").map(\.id) == ["run-b"]
            && reloaded.tryOns(phone: "15167912098").map(\.title) == ["宋制 · 清雅"]
            && reloaded.runways(phone: "13800138000").map(\.title) == ["仪式礼服"]
    }

    static func testSwitchAccountShowsOnlyThatAccount() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.saveTryOn(phone: "15167912098", item: SavedTryOn(id: "try-a", title: "账号甲", imageName: "look-01", cropX: 0.5, cropY: 0.2))
        store.saveTryOn(phone: "17557280909", item: SavedTryOn(id: "try-b", title: "账号乙", imageName: "look-03", cropX: 0.5, cropY: 0.2))
        return store.tryOns(phone: "15167912098").map(\.title) == ["账号甲"]
            && store.tryOns(phone: "17557280909").map(\.title) == ["账号乙"]
            && store.tryOns(phone: nil).isEmpty
    }

    static func testDeleteRemovesOnlyCurrentAccountItem() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.saveTryOn(phone: "15167912098", item: SavedTryOn(id: "try-a", title: "账号甲", imageName: "look-01", cropX: 0.5, cropY: 0.2))
        store.saveTryOn(phone: "17557280909", item: SavedTryOn(id: "try-b", title: "账号乙", imageName: "look-03", cropX: 0.5, cropY: 0.2))
        return store.deleteTryOn(phone: "15167912098", id: "try-a")
            && store.tryOns(phone: "15167912098").isEmpty
            && store.tryOns(phone: "17557280909").map(\.id) == ["try-b"]
    }

    static func testLogoutDoesNotErasePersistedAccountData() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.saveRunway(phone: "15167912098", item: SavedRunway(id: "run-a", title: "账号甲走秀", subtitle: "示例效果", imageName: "look-06", cropX: 0.5, cropY: 0.3))
        return store.runways(phone: nil).isEmpty
            && store.runways(phone: "15167912098").map(\.id) == ["run-a"]
    }

    static func testDeleteAccountClearsOnlyThatAccount() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.saveTryOn(phone: "15167912098", item: SavedTryOn(id: "try-a", title: "账号甲", imageName: "look-01", cropX: 0.5, cropY: 0.2))
        store.saveRunway(phone: "15167912098", item: SavedRunway(id: "run-a", title: "账号甲走秀", subtitle: "示例效果", imageName: "look-06", cropX: 0.5, cropY: 0.3))
        store.saveTryOn(phone: "17557280909", item: SavedTryOn(id: "try-b", title: "账号乙", imageName: "look-03", cropX: 0.5, cropY: 0.2))
        store.clear(phone: "15167912098")
        return store.tryOns(phone: "15167912098").isEmpty
            && store.runways(phone: "15167912098").isEmpty
            && store.tryOns(phone: "17557280909").map(\.id) == ["try-b"]
    }

    static func testSaveWithoutPhoneIsRejected() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        let item = SavedTryOn(id: "try-a", title: "未登录", imageName: "look-01", cropX: 0.5, cropY: 0.2)
        return store.saveTryOn(phone: nil, item: item) == false
            && store.tryOns(phone: nil).isEmpty
    }

    static func testAppleAccountIDIsIsolatedFromPhoneAccounts() -> Bool {
        let (defaults, store, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.saveTryOn(phone: "15167912098", item: SavedTryOn(id: "try-phone", title: "手机号账号", imageName: "look-01", cropX: 0.5, cropY: 0.2))
        store.saveTryOn(phone: "apple-abc123", item: SavedTryOn(id: "try-apple", title: "苹果账号", imageName: "look-02", cropX: 0.5, cropY: 0.2))
        let isolated = store.tryOns(phone: "15167912098").map(\.id) == ["try-phone"]
            && store.tryOns(phone: "apple-abc123").map(\.id) == ["try-apple"]
        store.clear(phone: "apple-abc123")
        return isolated
            && store.tryOns(phone: "apple-abc123").isEmpty
            && store.tryOns(phone: "15167912098").map(\.id) == ["try-phone"]
    }
}
