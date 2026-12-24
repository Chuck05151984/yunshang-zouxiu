import XCTest
@testable import YunshangZouxiu

final class AppleSignInTests: XCTestCase {
    func testNonceHashIsStableSHA256Hex() {
        XCTAssertEqual(
            AppleSignInNonce.sha256("nonce-one"),
            "f95b151b61cd9de4bb31d2d292199cef4c31332a989a06d2dcba4b8425c4abe7"
        )
        XCTAssertNotEqual(AppleSignInNonce.sha256("nonce-one"), AppleSignInNonce.sha256("nonce-two"))
        XCTAssertEqual(AppleSignInNonce.random(length: 24).count, 24)
    }
}
