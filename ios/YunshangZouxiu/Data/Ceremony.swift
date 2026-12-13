import Foundation

/// 仪式专区的三类。筛选「全部」时不传这一项。
enum CeremonyZone: String, CaseIterable, Identifiable {
    case wedding = "婚服"
    case comingOfAge = "成人礼"
    case festival = "节日"

    var id: String { rawValue }
}

/// 仪式专区里的一行。价格沿用已有仪式礼服，不另写一个起步价。
/// 只有已经有套餐详情的那一行，`packageID` 才有值。「查看」才打开它。
struct CeremonyOffering: Identifiable, Equatable {
    let id: String
    /// 两位数编号，例如 01。筛选之后仍用原来的编号。
    let number: String
    let zone: CeremonyZone
    let name: String
    /// 设计图上的两行说明，中间换行。
    let detail: String
    /// 起步价，人民币元。
    let startingPrice: Int
    /// 仓库里已有的示例图。没有设计图上的合影和台上照片时，用最接近的一张。
    let imageName: String
    /// 已有套餐详情时，「查看」打开这一套。没有对应详情时为空，不新做页面。
    let packageID: String?
}
