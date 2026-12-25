import Foundation

/// 一部示例剧。剧名是虚构的，不用真实剧名、剧照或演员姓名。
struct DramaSeries: Identifiable, Equatable {
    let id: String
    /// 列表上的两位数编号，例如 01。搜索之后不重排。
    let number: String
    let name: String
    /// 类型，例如古装、古装爱情。
    let genre: String
    /// 详情标题下的一句说明。
    let summary: String
    let imageName: String
    /// 和设计图 object-position 一样：这个百分比的点对齐相框上同一个百分比。
    let imageFocusX: Double
    let imageFocusY: Double
    /// 热度。列表从高到低排。
    let heat: Int
    let looks: [DramaRoleLook]

    var similarCount: Int { looks.count }
}

/// 一个角色的一套造型，以及店里风格相似的那一套。
struct DramaRoleLook: Identifiable, Equatable {
    let id: String
    /// 女主角、男主角这类称呼，不用演员姓名。
    let roleName: String
    /// 角色造型说明，例如明制红色礼服。
    let costumeName: String
    let similar: DramaSimilarLook
}

/// 店里风格相似的一套。名称和价格读已有套餐，不另写。
struct DramaSimilarLook: Equatable, Identifiable {
    let id: String
    /// 对应的已有套餐。试穿和打开详情都用这个。
    let packageID: String
    let name: String
    let startingPrice: Int
    let imageName: String
    let imageFocusX: Double
    let imageFocusY: Double
    /// 试妆里已有的款式。没有对应款式时是空的，试妆仍用原来的默认款式。
    let tryOnStyle: HanfuStyle?
}
