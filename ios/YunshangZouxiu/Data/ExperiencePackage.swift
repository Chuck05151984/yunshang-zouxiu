import Foundation

/// 套餐列表上的分类。接口「获取套餐列表」只收这三项；选「全部」时不传分类。
/// 清制、雅集都不在这个筛选里。雅集是卡片上的系列名，见 ExperiencePackage.seriesLabel。
enum PackageCategory: String, CaseIterable, Identifiable {
    case daily = "日常"
    case travel = "旅拍"
    case ceremony = "仪式"

    var id: String { rawValue }
}

/// 客人在套餐列表里看到的一套体验套餐。
/// 字段对应数据规范里的套餐。这一页只用列表要显示的那些。
struct ExperiencePackage: Identifiable, Equatable {
    let id: String
    /// 两位数编号，例如 01。
    let number: String
    let name: String
    /// 卡片上编号旁边的短标签。改版附图里第二套写的是「雅集」，筛选里没有这一项。
    let seriesLabel: String
    /// 筛选用的分类。雅集体验按数据规范归到日常，卡片上仍写雅集。
    let category: PackageCategory
    /// 产品说明里的包含项目，用「＋」连接。
    let includedItems: String
    /// 列表卡片上的包含项目。改版附图用顿号，仪式礼服不写「全程」。
    let includedLine: String
    /// 使用时长，例如「3 小时」。
    let duration: String
    /// 产品说明里的适合场景。
    let scene: String
    /// 列表卡片上时长和场景合成的那一行，按改版附图。
    let detailLine: String
    /// 起步价，人民币元。
    let startingPrice: Int
    /// 已约满仍出现在列表里。这一版还没有详情页，「查看」也不进入详情。
    let isFullyBooked: Bool
    /// 复用首页已有的示例造型图，不另做一套照片。
    let imageName: String
}
