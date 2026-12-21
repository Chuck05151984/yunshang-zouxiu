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
/// 1.1a 若服务端返回妆造时长、推荐景点和旅拍参考价，一并带上；本地兜底时这些值为空。
struct RunwayLook: Identifiable, Equatable {
    let number: String
    let name: String
    let category: RunwayCategory
    let itemCount: Int
    let startingPrice: Int
    let imageName: String
    let durationMinutes: Int?
    let recommendedSpots: [String]
    let soloPrice: Int?
    let buddyPrice: Int?
    let hotelVIPPrice: Int?

    var id: String { number }

    init(
        number: String,
        name: String,
        category: RunwayCategory,
        itemCount: Int,
        startingPrice: Int,
        imageName: String,
        durationMinutes: Int? = nil,
        recommendedSpots: [String] = [],
        soloPrice: Int? = nil,
        buddyPrice: Int? = nil,
        hotelVIPPrice: Int? = nil
    ) {
        self.number = number
        self.name = name
        self.category = category
        self.itemCount = itemCount
        self.startingPrice = startingPrice
        self.imageName = imageName
        self.durationMinutes = durationMinutes
        self.recommendedSpots = recommendedSpots
        self.soloPrice = soloPrice
        self.buddyPrice = buddyPrice
        self.hotelVIPPrice = hotelVIPPrice
    }

    var hasTravelInfo: Bool {
        durationMinutes != nil || !recommendedSpots.isEmpty || soloPrice != nil || buddyPrice != nil
    }
}
