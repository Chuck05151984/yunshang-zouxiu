import Foundation

/// 客人端向服务端要数据的地方。页面只跟这一层打交道。
/// 第一版读 SampleData。以后接真实服务时，改这一层的实现，页面尽量不动。
enum GuestDataError: Error {
    case lookListMissing
}

protocol GuestDataAccessing {
    /// 获取首页走秀造型。分类不传就是全部。
    func fetchHomeRunwayLooks(category: RunwayCategory?) async throws -> [RunwayLook]

    /// 获取造型清单。参数是首页当前定格的那一套。
    func fetchLookList(for look: RunwayLook) async throws -> LookListContent
}

struct SampleGuestDataAccess: GuestDataAccessing {
    func fetchHomeRunwayLooks(category: RunwayCategory?) async throws -> [RunwayLook] {
        let looks = SampleData.homeRunwayLooks
        guard let category else { return looks }
        return looks.filter { $0.category == category }
    }

    func fetchLookList(for look: RunwayLook) async throws -> LookListContent {
        guard let list = SampleData.lookList(number: look.number) else {
            throw GuestDataError.lookListMissing
        }
        return list
    }
}
