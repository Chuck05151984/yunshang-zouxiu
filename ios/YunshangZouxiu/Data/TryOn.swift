import Foundation

/// 试妆页的汉服款式。顺序按已确认的设计图：明制、唐制、宋制、清制。
/// 产品说明只写了唐制、宋制、明制。设计图有清制，以设计图为准。
enum HanfuStyle: String, CaseIterable, Identifiable, Equatable {
    case ming = "明制"
    case tang = "唐制"
    case song = "宋制"
    case qing = "清制"

    var id: String { rawValue }
}

/// 妆容。顺序按设计图。
enum MakeupLook: String, CaseIterable, Identifiable, Equatable {
    case elegant = "清雅"
    case vivid = "明艳"
    case vintage = "复古"

    var id: String { rawValue }
}

/// 发型。顺序按设计图。
enum HairStyle: String, CaseIterable, Identifiable, Equatable {
    case updo = "盘发"
    case down = "披发"
    case doubleBuns = "双髻"

    var id: String { rawValue }
}

/// 「获取试妆选项」交回来的内容。套餐造型用已经有的体验套餐，不另写一套名称。
struct TryOnOptions: Equatable {
    let styles: [HanfuStyle]
    let makeups: [MakeupLook]
    let hairs: [HairStyle]
    let packages: [ExperiencePackage]
    /// 没有从套餐详情带造型时，设计图上选中的是全套旅拍。
    let defaultPackageID: String

    /// 设计图默认是明制、清雅、盘发。从套餐详情进来时改选那一套，款式妆容发型仍可改。
    /// 从剧集详情进来时，有对应款式就改选那一款。款式对不上时仍用明制，不新造造型。
    func initialSelection(presetPackageID: String?, presetStyle: HanfuStyle? = nil) -> TryOnSelection? {
        let style: HanfuStyle?
        if let presetStyle, styles.contains(presetStyle) {
            style = presetStyle
        } else {
            style = styles.first(where: { $0 == .ming }) ?? styles.first
        }
        guard
            let style,
            let makeup = makeups.first(where: { $0 == .elegant }) ?? makeups.first,
            let hair = hairs.first(where: { $0 == .updo }) ?? hairs.first
        else {
            return nil
        }
        let packageID: String?
        if let presetPackageID {
            packageID = packages.contains(where: { $0.id == presetPackageID }) ? presetPackageID : nil
        } else {
            packageID = packages.contains(where: { $0.id == defaultPackageID }) ? defaultPackageID : nil
        }
        return TryOnSelection(style: style, makeup: makeup, hair: hair, packageID: packageID)
    }
}

/// 这一次准备生成的造型。套餐可以不选，这时只用款式、妆容和发型。
struct TryOnSelection: Equatable {
    var style: HanfuStyle
    var makeup: MakeupLook
    var hair: HairStyle
    var packageID: String?
}

/// 上传照片之后的判断。不合格时用产品说明里的那句提示。
struct TryOnPhotoResult: Equatable {
    let accepted: Bool
    let message: String?

    static let accepted = TryOnPhotoResult(accepted: true, message: nil)

    static let unclear = TryOnPhotoResult(
        accepted: false,
        message: "请换一张正面清晰的照片"
    )
}

/// 结果页造型清单里的一行。价格不在试妆结果里显示。
struct TryOnLookLine: Identifiable, Equatable {
    let category: String
    let name: String

    var id: String { category }
}

/// 「生成试妆效果」交回来的一次示例效果。第一版的图是已有造型图，不是真人生成。
struct TryOnEffect: Identifiable, Equatable {
    let id: String
    let imageName: String
    let title: String
    /// 选了套餐时，用款式、妆容、发型做副标题。没选套餐时标题里已经有这三项。
    let subtitle: String?
    /// 对比小图下面的两行字。
    let compareTitle: String
    let compareDetail: String
    let lines: [TryOnLookLine]
    let selection: TryOnSelection
}

/// 「生成走秀视频」交回来的一段。第一版没有视频文件，用试妆效果那张示例图走一段。
struct RunwayVideoSample: Equatable {
    /// 设计图上这一段是 8 秒。以后换成真视频时，由接口返回实际时长。
    static let sampleDuration: TimeInterval = 8

    let effect: TryOnEffect
    let imageName: String
    let duration: TimeInterval
    /// 第一版都是示例，页面据此写「示例效果」。
    let isSample: Bool
}
