import Foundation

/// 合作地点页上的城市。设计图是杭州、乌镇、横店，默认杭州。
enum PartnerCity: String, CaseIterable, Identifiable {
    case hangzhou = "杭州"
    case wuzhen = "乌镇"
    case hengdian = "横店"

    var id: String { rawValue }

    /// 示例数据里的编号，避免把城市名写进 id。
    var sampleCode: String {
        switch self {
        case .hangzhou:
            return "hangzhou"
        case .wuzhen:
            return "wuzhen"
        case .hengdian:
            return "hengdian"
        }
    }
}

/// 列表上的三类。客人端按产品说明只列景区、酒店、旅拍点。
enum PartnerPlaceKind: String, Equatable {
    case scenic = "景区"
    case hotel = "酒店"
    case photoSpot = "旅拍点"

    var sampleCode: String {
        switch self {
        case .scenic:
            return "scenic"
        case .hotel:
            return "hotel"
        case .photoSpot:
            return "photo"
        }
    }
}

/// 合作状态。客人端只显示合作中的地点。
enum PartnerCooperation: String, Equatable {
    case active = "合作中"
    case paused = "已暂停"
}

/// 一个城市里的一行地点。名称是示例，不是真实合作商家。
struct PartnerPlace: Identifiable, Equatable {
    let id: String
    let city: PartnerCity
    /// 两位数编号，例如 01。每个城市各自从 01 排。
    let number: String
    let kind: PartnerPlaceKind
    let name: String
    /// 列表行上的一句，例如「可选取景点」「支持送到酒店」。
    let rowNote: String
    let imageName: String
    /// 后台上传的照片地址。空着时仍用客户端资源名 `imageName`。
    let imageURL: String
    /// 缩略图竖直裁切，和设计图 object-position 的第二个百分比一致。0 靠上，1 靠下。
    let imageFocusY: Double
    let supportsHotelDelivery: Bool
    /// 景区的可选取景点。酒店和旅拍点没有这项，就是空的。
    let selectableSpots: [String]
    /// 可约套餐的编号，价格到已有套餐里去读。
    let packageIDs: [String]
    let status: PartnerCooperation

    init(
        id: String,
        city: PartnerCity,
        number: String,
        kind: PartnerPlaceKind,
        name: String,
        rowNote: String,
        imageName: String,
        imageFocusY: Double,
        supportsHotelDelivery: Bool,
        selectableSpots: [String],
        packageIDs: [String],
        status: PartnerCooperation,
        imageURL: String = ""
    ) {
        self.id = id
        self.city = city
        self.number = number
        self.kind = kind
        self.name = name
        self.rowNote = rowNote
        self.imageName = imageName
        self.imageURL = imageURL
        self.imageFocusY = imageFocusY
        self.supportsHotelDelivery = supportsHotelDelivery
        self.selectableSpots = selectableSpots
        self.packageIDs = packageIDs
        self.status = status
    }
}

/// 「获取地点可约套餐」交回来的一行。名称和起步价都是已有套餐上的，不另写。
struct PartnerPlacePackageLine: Identifiable, Equatable {
    let packageID: String
    let name: String
    /// 设计图上名称旁边的短句，例如「园林或古镇」。
    let scene: String
    let startingPrice: Int

    var id: String { packageID }
}

/// 选中一个地点后，在本页下方显示的内容。
struct PartnerPlaceDetail: Equatable {
    let placeID: String
    let name: String
    let selectableSpots: [String]
    let supportsHotelDelivery: Bool
    let packages: [PartnerPlacePackageLine]
}
