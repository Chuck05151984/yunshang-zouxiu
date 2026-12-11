import Foundation

/// 客人端向服务端要数据的地方。页面只跟这一层打交道。
/// 第一版读 SampleData。以后接真实服务时，改这一层的实现，页面尽量不动。
protocol GuestDataAccessing {
    /// 获取首页走秀造型。分类不传就是全部。
    func fetchHomeRunwayLooks(category: RunwayCategory?) async throws -> [RunwayLook]

    /// 首页右上角预约单上的数字。预约单页面文档未写明，第一版只提供示例数字。
    var sampleReservationBadgeCount: Int { get }
}

struct SampleGuestDataAccess: GuestDataAccessing {
    var sampleReservationBadgeCount: Int {
        SampleData.reservationBadgeCount
    }

    func fetchHomeRunwayLooks(category: RunwayCategory?) async throws -> [RunwayLook] {
        let looks = SampleData.homeRunwayLooks
        guard let category else { return looks }
        return looks.filter { $0.category == category }
    }
}
