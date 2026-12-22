import Foundation

/// 「我的」上的试妆、走秀缩略图。
struct ProfileThumbnail: Identifiable, Equatable {
    let id: String
    let caption: String
    let imageName: String
}

/// 获取我的试妆和走秀时一起返回。页面上各画一排缩略图。
struct MySavedLooks: Equatable {
    let tryOns: [ProfileThumbnail]
    let runways: [ProfileThumbnail]
}

/// 「我的试妆」里的一张已保存效果。
/// 裁切按设计图的 object-position：横向、纵向都是 0 到 1。
struct SavedTryOn: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    let imageName: String
    let cropX: Double
    let cropY: Double
}

/// 「我的走秀」里保存过的一段。
/// 裁切按设计图的 object-position：横向、纵向都是 0 到 1。
/// 字段都不写初始值。带初始值的 let 不会进入合成的逐项初始化，调用处就传不进去。
struct SavedRunway: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    /// 封面下面的小灰字。
    let subtitle: String
    let imageName: String
    let cropX: Double
    let cropY: Double
}
