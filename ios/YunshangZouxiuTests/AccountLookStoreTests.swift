import XCTest
@testable import YunshangZouxiu

final class AccountLookStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var store: AccountLookStore!
    private let suiteName = "yunshang.accountLooks.tests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        store = AccountLookStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        super.tearDown()
    }

    func testNewAccountAndLoggedOutStartEmpty() {
        XCTAssertTrue(store.tryOns(phone: "15167912098").isEmpty)
        XCTAssertTrue(store.runways(phone: "15167912098").isEmpty)
        XCTAssertTrue(store.tryOns(phone: nil).isEmpty)
        XCTAssertTrue(store.runways(phone: "").isEmpty)
        XCTAssertTrue(store.looks(phone: nil).tryOns.isEmpty)
        XCTAssertTrue(store.looks(phone: nil).runways.isEmpty)
    }

    func testAccountsAreIsolatedAndPersist() {
        let first = SavedTryOn(id: "try-a", title: "宋制 · 清雅", imageName: "look-02", cropX: 0.5, cropY: 0.18)
        let second = SavedRunway(id: "run-b", title: "仪式礼服", subtitle: "示例效果", imageName: "look-06", cropX: 0.5, cropY: 0.3)

        XCTAssertTrue(store.saveTryOn(phone: "15167912098", item: first))
        XCTAssertTrue(store.saveRunway(phone: "13800138000", item: second))

        XCTAssertEqual(store.tryOns(phone: "15167912098").map(\.id), ["try-a"])
        XCTAssertTrue(store.runways(phone: "15167912098").isEmpty)
        XCTAssertTrue(store.tryOns(phone: "13800138000").isEmpty)
        XCTAssertEqual(store.runways(phone: "13800138000").map(\.id), ["run-b"])

        let reloaded = AccountLookStore(defaults: defaults)
        XCTAssertEqual(reloaded.tryOns(phone: "15167912098").map(\.title), ["宋制 · 清雅"])
        XCTAssertEqual(reloaded.runways(phone: "13800138000").map(\.title), ["仪式礼服"])
    }

    func testSwitchAccountShowsOnlyThatAccount() {
        store.saveTryOn(
            phone: "15167912098",
            item: SavedTryOn(id: "try-a", title: "账号甲", imageName: "look-01", cropX: 0.5, cropY: 0.2)
        )
        store.saveTryOn(
            phone: "17557280909",
            item: SavedTryOn(id: "try-b", title: "账号乙", imageName: "look-03", cropX: 0.5, cropY: 0.2)
        )

        XCTAssertEqual(store.tryOns(phone: "15167912098").map(\.title), ["账号甲"])
        XCTAssertEqual(store.tryOns(phone: "17557280909").map(\.title), ["账号乙"])
        XCTAssertTrue(store.tryOns(phone: nil).isEmpty)
    }

    func testDeleteRemovesOnlyCurrentAccountItem() {
        store.saveTryOn(
            phone: "15167912098",
            item: SavedTryOn(id: "try-a", title: "账号甲", imageName: "look-01", cropX: 0.5, cropY: 0.2)
        )
        store.saveTryOn(
            phone: "17557280909",
            item: SavedTryOn(id: "try-b", title: "账号乙", imageName: "look-03", cropX: 0.5, cropY: 0.2)
        )

        XCTAssertTrue(store.deleteTryOn(phone: "15167912098", id: "try-a"))
        XCTAssertTrue(store.tryOns(phone: "15167912098").isEmpty)
        XCTAssertEqual(store.tryOns(phone: "17557280909").map(\.id), ["try-b"])
    }

    func testLogoutDoesNotErasePersistedAccountData() {
        store.saveRunway(
            phone: "15167912098",
            item: SavedRunway(id: "run-a", title: "账号甲走秀", subtitle: "示例效果", imageName: "look-06", cropX: 0.5, cropY: 0.3)
        )

        XCTAssertTrue(store.runways(phone: nil).isEmpty)
        XCTAssertEqual(store.runways(phone: "15167912098").map(\.id), ["run-a"])
    }

    func testDeleteAccountClearsOnlyThatAccount() {
        store.saveTryOn(
            phone: "15167912098",
            item: SavedTryOn(id: "try-a", title: "账号甲", imageName: "look-01", cropX: 0.5, cropY: 0.2)
        )
        store.saveRunway(
            phone: "15167912098",
            item: SavedRunway(id: "run-a", title: "账号甲走秀", subtitle: "示例效果", imageName: "look-06", cropX: 0.5, cropY: 0.3)
        )
        store.saveTryOn(
            phone: "17557280909",
            item: SavedTryOn(id: "try-b", title: "账号乙", imageName: "look-03", cropX: 0.5, cropY: 0.2)
        )

        store.clear(phone: "15167912098")

        XCTAssertTrue(store.tryOns(phone: "15167912098").isEmpty)
        XCTAssertTrue(store.runways(phone: "15167912098").isEmpty)
        XCTAssertEqual(store.tryOns(phone: "17557280909").map(\.id), ["try-b"])
    }

    func testSaveWithoutPhoneIsRejected() {
        let item = SavedTryOn(id: "try-a", title: "未登录", imageName: "look-01", cropX: 0.5, cropY: 0.2)
        XCTAssertFalse(store.saveTryOn(phone: nil, item: item))
        XCTAssertTrue(store.tryOns(phone: nil).isEmpty)
    }

    func testAppleAccountIDIsIsolatedFromPhoneAccounts() {
        store.saveTryOn(
            phone: "15167912098",
            item: SavedTryOn(id: "try-phone", title: "手机号账号", imageName: "look-01", cropX: 0.5, cropY: 0.2)
        )
        store.saveTryOn(
            phone: "apple-abc123",
            item: SavedTryOn(id: "try-apple", title: "苹果账号", imageName: "look-02", cropX: 0.5, cropY: 0.2)
        )

        XCTAssertEqual(store.tryOns(phone: "15167912098").map(\.id), ["try-phone"])
        XCTAssertEqual(store.tryOns(phone: "apple-abc123").map(\.id), ["try-apple"])
        XCTAssertTrue(store.runways(phone: "apple-abc123").isEmpty)

        store.clear(phone: "apple-abc123")
        XCTAssertTrue(store.tryOns(phone: "apple-abc123").isEmpty)
        XCTAssertEqual(store.tryOns(phone: "15167912098").map(\.id), ["try-phone"])
    }
}
