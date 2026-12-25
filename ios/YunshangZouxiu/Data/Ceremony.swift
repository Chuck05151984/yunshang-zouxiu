import Foundation

/// 仪式专区的三类。筛选「全部」时不传这一项。
enum CeremonyZone: String, CaseIterable, Identifiable {
    case wedding = "婚服"
    case comingOfAge = "成人礼"
    case festival = "节日"

    var id: String { rawValue }
}

/// 仪式专区里的一行。价格沿用已有仪式礼服，不另写一个起步价。
/// 「查看」打开 `packageID`。三行都指向已有的仪式礼服，不另做页面。
struct CeremonyOffering: Identifiable, Equatable {
    /// 已有的仪式礼服。三行「查看」和「预约咨询」都用这一套，不加项。
    static let sharedPackageID = "package-ceremony"

    let id: String
    /// 两位数编号，例如 01。筛选之后仍用原来的编号。
    let number: String
    let zone: CeremonyZone
    let name: String
    /// 设计图上的两行说明，中间换行。
    let detail: String
    /// 起步价，人民币元。
    let startingPrice: Int
    /// 设计图上的那张照片。只给仪式专区用。
    let imageName: String
    /// 缩略图竖直裁切，和设计图 object-position 的第二个百分比一致。0 靠上，1 靠下。
    let imageFocusY: Double
    /// 「查看」打开这一套。三行都是仪式礼服。没有编号时为空，不新做页面。
    let packageID: String?
}
