import Foundation

/// 套餐列表上的分类。接口「获取套餐列表」只收这三项；选「全部」时不传分类。
/// 清制、雅集都不在这个筛选里。雅集是卡片上的系列名，见 ExperiencePackage.seriesLabel。
enum PackageCategory: String, CaseIterable, Identifiable {
    case daily = "日常"
    case travel = "旅拍"
    case ceremony = "仪式"

    var id: String { rawValue }
}

/// 客人看到的一套体验套餐。列表和详情用同一份，避免两套价格。
/// 列表卡片只用其中一部分。一句简介在详情里，可选加项也在详情里。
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
    /// 详情页的一句简介。按已有的包含项目和适合场景写成短句，不另起价格。
    let summary: String
    /// 起步价，人民币元。
    let startingPrice: Int
    /// 已约满仍出现在列表里，也可以打开详情查看。
    let isFullyBooked: Bool
    /// 复用首页已有的示例造型图，不另做一套照片。列表和详情用同一张。
    let imageName: String

    /// 详情「包含项目」上的一粒一粒。按产品说明里的「＋」拆开，不能取消。
    var includedNames: [String] {
        includedItems.split(separator: "＋").map { String($0) }
    }
}

/// 详情页可以加、也可以取消的一项。价格是人民币元。
struct PackageAddOn: Identifiable, Equatable {
    let id: String
    let name: String
    let price: Int
}

/// 「获取套餐详情」交回来的内容：这一套，加上可选加项。
struct ExperiencePackageDetail: Equatable {
    let package: ExperiencePackage
    let addOns: [PackageAddOn]
}
