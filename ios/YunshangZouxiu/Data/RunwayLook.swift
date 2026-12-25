import Foundation

/// 首页分类。清制仍待确认，这里不加。
enum RunwayCategory: String, CaseIterable, Identifiable {
    case all = "全部"
    case tang = "唐制"
    case song = "宋制"
    case ming = "明制"
    case ceremony = "仪式"

    var id: String { rawValue }

    /// 传给「获取首页走秀造型」。选「全部」时不带分类。
    var requestCategory: RunwayCategory? {
        self == .all ? nil : self
    }
}

/// 首页走秀里的一套造型。字段对应数据规范里的首页走秀造型。
struct RunwayLook: Identifiable, Equatable {
    let number: String
    let name: String
    let category: RunwayCategory
    let itemCount: Int
    let startingPrice: Int
    let imageName: String

    var id: String { number }
}
