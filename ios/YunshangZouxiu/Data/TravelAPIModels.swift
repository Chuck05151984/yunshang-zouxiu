import Foundation

/// 1.1a 横店旅拍接口的字段名、枚举值和 PR #38 服务端完全一致。
/// 页面只显示中文名称，不把接口里的英文枚举露给客人。

enum TravelSession: String, CaseIterable, Identifiable {
    case morning = "morning_0630"
    case sunset = "sunset_1400"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .morning: return "早起清凉场 06:30"
        case .sunset: return "日落夜景场 14:00"
        }
    }
}

enum TravelServiceMode: String, CaseIterable, Identifiable {
    case studioHub = "studio_hub"
    case hotelVIP = "hotel_vip"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .studioHub: return "妆造工作室集合"
        case .hotelVIP: return "酒店上门妆造"
        }
    }
}

enum TravelBookingMode {
    static let solo = "solo"
}

enum TravelOrderStatus: String, CaseIterable, Identifiable {
    case pending
    case confirmed
    case styling
    case shooting
    case delivered
    case canceled

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pending: return "待确认"
        case .confirmed: return "已确认"
        case .styling: return "妆造中"
        case .shooting: return "拍摄中"
        case .delivered: return "成片已交付"
        case .canceled: return "已取消"
        }
    }

    /// 拍摄日进度。已取消单独显示，不排进这条进度。
    static let progressSteps: [TravelOrderStatus] = [
        .pending, .confirmed, .styling, .shooting, .delivered
    ]
}

enum TravelDeliveryCategory: String {
    case original
    case retouched
    case video

    var label: String {
        switch self {
        case .original: return "原片底片"
        case .retouched: return "精修图"
        case .video: return "走秀短视频"
        }
    }
}

enum HengdianSpot {
    static let all = ["秦王宫", "清明上河图", "明清宫苑", "广州街·香港街"]
}

struct TravelAddOn: Codable, Equatable, Identifiable, Hashable {
    let id: String
    let name: String
    let price: Int

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case name = "名称"
        case price = "价格"
    }
}

struct TravelLookPackage: Codable, Equatable {
    let name: String
    let summary: String
    let includedItems: String
    let duration: String
    let scene: String
    let deliverables: String
    let sessions: [String]
    let serviceModes: [String]
    let studioHub: String
    let studioAddress: String
    let addOns: [TravelAddOn]

    enum CodingKeys: String, CodingKey {
        case name = "名称"
        case summary = "简介"
        case includedItems = "包含项目"
        case duration = "使用时长"
        case scene = "适合场景"
        case deliverables = "成片交付"
        case sessions = "黄金光线场次"
        case serviceModes = "服务方式"
        case studioHub = "默认妆造工作室"
        case studioAddress = "工作室地址"
        case addOns = "可选加项"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        includedItems = try container.decodeIfPresent(String.self, forKey: .includedItems) ?? ""
        duration = try container.decodeIfPresent(String.self, forKey: .duration) ?? ""
        scene = try container.decodeIfPresent(String.self, forKey: .scene) ?? ""
        deliverables = try container.decodeIfPresent(String.self, forKey: .deliverables) ?? ""
        sessions = try container.decodeIfPresent([String].self, forKey: .sessions) ?? []
        serviceModes = try container.decodeIfPresent([String].self, forKey: .serviceModes) ?? []
        studioHub = try container.decodeIfPresent(String.self, forKey: .studioHub) ?? ""
        studioAddress = try container.decodeIfPresent(String.self, forKey: .studioAddress) ?? ""
        addOns = try container.decodeIfPresent([TravelAddOn].self, forKey: .addOns) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(summary, forKey: .summary)
        try container.encode(includedItems, forKey: .includedItems)
        try container.encode(duration, forKey: .duration)
        try container.encode(scene, forKey: .scene)
        try container.encode(deliverables, forKey: .deliverables)
        try container.encode(sessions, forKey: .sessions)
        try container.encode(serviceModes, forKey: .serviceModes)
        try container.encode(studioHub, forKey: .studioHub)
        try container.encode(studioAddress, forKey: .studioAddress)
        try container.encode(addOns, forKey: .addOns)
    }
}

struct TravelLookCard: Codable, Equatable, Identifiable {
    let number: String
    let name: String
    let category: String
    let itemCount: Int
    let startingPrice: Int
    let imageName: String
    let durationMinutes: Int
    let recommendedSpots: [String]
    let soloPrice: Int
    let buddyPrice: Int
    let hotelVIPPrice: Int
    let package: TravelLookPackage

    var id: String { number }

    enum CodingKeys: String, CodingKey {
        case number = "编号"
        case name = "名称"
        case category = "分类"
        case itemCount = "包含项目数"
        case startingPrice = "起步价"
        case imageName = "模特图片"
        case durationMinutes = "妆造时长分钟"
        case recommendedSpots = "推荐景点"
        case soloPrice = "单人价格"
        case buddyPrice = "双人同行价格"
        case hotelVIPPrice = "酒店上门妆造加价"
        case package = "套餐详情"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        number = try container.decode(String.self, forKey: .number)
        name = try container.decode(String.self, forKey: .name)
        category = try container.decode(String.self, forKey: .category)
        itemCount = try container.decodeIfPresent(Int.self, forKey: .itemCount) ?? 0
        startingPrice = try container.decodeIfPresent(Int.self, forKey: .startingPrice) ?? 0
        imageName = try container.decodeIfPresent(String.self, forKey: .imageName) ?? ""
        durationMinutes = try container.decodeIfPresent(Int.self, forKey: .durationMinutes) ?? 0
        recommendedSpots = try container.decodeIfPresent([String].self, forKey: .recommendedSpots) ?? []
        soloPrice = try container.decodeIfPresent(Int.self, forKey: .soloPrice) ?? startingPrice
        buddyPrice = try container.decodeIfPresent(Int.self, forKey: .buddyPrice) ?? 0
        hotelVIPPrice = try container.decodeIfPresent(Int.self, forKey: .hotelVIPPrice) ?? 0
        package = try container.decodeIfPresent(TravelLookPackage.self, forKey: .package)
            ?? TravelLookPackage.empty
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(number, forKey: .number)
        try container.encode(name, forKey: .name)
        try container.encode(category, forKey: .category)
        try container.encode(itemCount, forKey: .itemCount)
        try container.encode(startingPrice, forKey: .startingPrice)
        try container.encode(imageName, forKey: .imageName)
        try container.encode(durationMinutes, forKey: .durationMinutes)
        try container.encode(recommendedSpots, forKey: .recommendedSpots)
        try container.encode(soloPrice, forKey: .soloPrice)
        try container.encode(buddyPrice, forKey: .buddyPrice)
        try container.encode(hotelVIPPrice, forKey: .hotelVIPPrice)
        try container.encode(package, forKey: .package)
    }

    func asRunwayLook() -> RunwayLook? {
        guard let category = RunwayCategory(rawValue: category), category != .all else {
            return nil
        }
        return RunwayLook(
            number: number,
            name: name,
            category: category,
            itemCount: itemCount,
            startingPrice: startingPrice,
            imageName: imageName,
            durationMinutes: durationMinutes > 0 ? durationMinutes : nil,
            recommendedSpots: recommendedSpots,
            soloPrice: soloPrice > 0 ? soloPrice : nil,
            buddyPrice: buddyPrice > 0 ? buddyPrice : nil,
            hotelVIPPrice: hotelVIPPrice > 0 ? hotelVIPPrice : nil
        )
    }
}

extension TravelLookPackage {
    static let empty = TravelLookPackage(
        name: "",
        summary: "",
        includedItems: "",
        duration: "",
        scene: "",
        deliverables: "",
        sessions: [],
        serviceModes: [],
        studioHub: "",
        studioAddress: "",
        addOns: []
    )

    init(
        name: String,
        summary: String,
        includedItems: String,
        duration: String,
        scene: String,
        deliverables: String,
        sessions: [String],
        serviceModes: [String],
        studioHub: String,
        studioAddress: String,
        addOns: [TravelAddOn]
    ) {
        self.name = name
        self.summary = summary
        self.includedItems = includedItems
        self.duration = duration
        self.scene = scene
        self.deliverables = deliverables
        self.sessions = sessions
        self.serviceModes = serviceModes
        self.studioHub = studioHub
        self.studioAddress = studioAddress
        self.addOns = addOns
    }
}

struct TravelPriceLine: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let price: Int

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case name = "名称"
        case price = "价格"
    }
}

struct TravelTimelineStep: Codable, Equatable, Identifiable {
    let name: String
    let time: String

    var id: String { name + time }

    enum CodingKeys: String, CodingKey {
        case name = "名称"
        case time = "时间"
    }
}

struct TravelDeliveryItem: Codable, Equatable, Identifiable {
    let id: String
    let orderID: String
    let category: String
    let categoryLabel: String
    let title: String
    let caption: String
    let url: String
    let externalURL: String
    let sortOrder: Int
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case orderID = "订单编号"
        case category = "类别"
        case categoryLabel = "类别名称"
        case title = "标题"
        case caption = "说明"
        case url = "地址"
        case externalURL = "外部地址"
        case sortOrder = "排序"
        case createdAt = "上传时间"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        orderID = try container.decodeIfPresent(String.self, forKey: .orderID) ?? ""
        category = try container.decodeIfPresent(String.self, forKey: .category) ?? ""
        categoryLabel = try container.decodeIfPresent(String.self, forKey: .categoryLabel) ?? ""
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        caption = try container.decodeIfPresent(String.self, forKey: .caption) ?? ""
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
        externalURL = try container.decodeIfPresent(String.self, forKey: .externalURL) ?? ""
        sortOrder = try container.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(orderID, forKey: .orderID)
        try container.encode(category, forKey: .category)
        try container.encode(categoryLabel, forKey: .categoryLabel)
        try container.encode(title, forKey: .title)
        try container.encode(caption, forKey: .caption)
        try container.encode(url, forKey: .url)
        try container.encode(externalURL, forKey: .externalURL)
        try container.encode(sortOrder, forKey: .sortOrder)
        try container.encode(createdAt, forKey: .createdAt)
    }

    var isVideo: Bool {
        category == TravelDeliveryCategory.video.rawValue
    }
}

struct TravelDeliveryAlbum: Codable, Equatable {
    let original: [TravelDeliveryItem]
    let retouched: [TravelDeliveryItem]
    let video: [TravelDeliveryItem]
    let items: [TravelDeliveryItem]

    enum CodingKeys: String, CodingKey {
        case original = "原片底片"
        case retouched = "精修图"
        case video = "走秀短视频"
        case items = "全部"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        original = try container.decodeIfPresent([TravelDeliveryItem].self, forKey: .original) ?? []
        retouched = try container.decodeIfPresent([TravelDeliveryItem].self, forKey: .retouched) ?? []
        video = try container.decodeIfPresent([TravelDeliveryItem].self, forKey: .video) ?? []
        items = try container.decodeIfPresent([TravelDeliveryItem].self, forKey: .items) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(original, forKey: .original)
        try container.encode(retouched, forKey: .retouched)
        try container.encode(video, forKey: .video)
        try container.encode(items, forKey: .items)
    }

    static let empty = TravelDeliveryAlbum(original: [], retouched: [], video: [], items: [])

    init(
        original: [TravelDeliveryItem],
        retouched: [TravelDeliveryItem],
        video: [TravelDeliveryItem],
        items: [TravelDeliveryItem]
    ) {
        self.original = original
        self.retouched = retouched
        self.video = video
        self.items = items
    }

    var isEmpty: Bool {
        original.isEmpty && retouched.isEmpty && video.isEmpty && items.isEmpty
    }
}

/// 造型快照里服务端写下的字段。缺字段时页面仍能打开。
struct TravelLookSnapshot: Equatable {
    var number: String = ""
    var name: String = ""
    var category: String = ""
    var imageName: String = ""
    var durationMinutes: Int = 0
    var soloPrice: Int = 0
    var buddyPrice: Int = 0
    var hotelVIPPrice: Int = 0
    var deliverables: String = ""

    init(dictionary: [String: TravelJSONValue]) {
        number = dictionary["编号"]?.stringValue ?? ""
        name = dictionary["名称"]?.stringValue ?? ""
        category = dictionary["分类"]?.stringValue ?? ""
        imageName = dictionary["模特图片"]?.stringValue ?? ""
        durationMinutes = dictionary["妆造时长分钟"]?.intValue ?? 0
        soloPrice = dictionary["单人价格"]?.intValue ?? 0
        buddyPrice = dictionary["双人同行价格"]?.intValue ?? 0
        hotelVIPPrice = dictionary["酒店上门妆造加价"]?.intValue ?? 0
        deliverables = dictionary["成片交付"]?.stringValue ?? ""
    }
}

enum TravelJSONValue: Codable, Equatable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case object([String: TravelJSONValue])
    case array([TravelJSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: TravelJSONValue].self) {
            self = .object(value)
        } else if let value = try? container.decode([TravelJSONValue].self) {
            self = .array(value)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let value): return value
        case .int(let value): return String(value)
        case .double(let value): return String(value)
        default: return nil
        }
    }

    var intValue: Int? {
        switch self {
        case .int(let value): return value
        case .double(let value): return Int(value)
        case .string(let value): return Int(value)
        default: return nil
        }
    }
}

struct TravelBookingOrder: Codable, Equatable, Identifiable {
    let id: String
    let orderNo: String
    let guestPhone: String
    let guestName: String
    let lookNumber: String
    let packageID: String
    let lookSnapshot: [String: TravelJSONValue]
    let packageSnapshot: [String: TravelJSONValue]
    let bookingMode: String
    let bookingModeLabel: String
    let shootDate: String
    let session: String
    let sessionLabel: String
    let scenicSpot: String
    let serviceMode: String
    let serviceModeLabel: String
    let hotelName: String
    let hotelRoomNote: String
    let heightCM: Int
    let weightKG: Int
    let clothingSize: String
    let basePrice: Int
    let addOns: [TravelPriceLine]
    let addOnsTotal: Int
    let totalPrice: Int
    let deliverablesSummary: String
    let status: String
    let statusLabel: String
    let studioHubName: String
    let studioHubAddress: String
    let partnerShopNote: String
    let stylistNote: String
    let shuttleNote: String
    let meetTime: String
    let departTime: String
    let shootTime: String
    let returnTime: String
    let createdAt: String
    let updatedAt: String
    let timeline: [TravelTimelineStep]
    let delivery: TravelDeliveryAlbum

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case orderNo = "订单号"
        case guestPhone = "手机号"
        case guestName = "姓名"
        case lookNumber = "造型编号"
        case packageID = "套餐编号"
        case lookSnapshot = "造型快照"
        case packageSnapshot = "套餐快照"
        case bookingMode = "预约模式"
        case bookingModeLabel = "预约模式名称"
        case shootDate = "拍摄日期"
        case session = "黄金光线场次"
        case sessionLabel = "场次名称"
        case scenicSpot = "横店景点"
        case serviceMode = "服务方式"
        case serviceModeLabel = "服务方式名称"
        case hotelName = "酒店名称"
        case hotelRoomNote = "房间备注"
        case heightCM = "身高厘米"
        case weightKG = "体重公斤"
        case clothingSize = "服装尺码"
        case basePrice = "基础价格"
        case addOns = "已选加项"
        case addOnsTotal = "加项合计"
        case totalPrice = "总价"
        case deliverablesSummary = "成片交付说明"
        case status = "状态"
        case statusLabel = "状态名称"
        case studioHubName = "妆造工作室"
        case studioHubAddress = "工作室地址"
        case partnerShopNote = "合作店备注"
        case stylistNote = "妆造师备注"
        case shuttleNote = "接驳备注"
        case meetTime = "集合时间"
        case departTime = "出发时间"
        case shootTime = "开拍时间"
        case returnTime = "返回时间"
        case createdAt = "提交时间"
        case updatedAt = "更新时间"
        case timeline = "拍摄日行程"
        case delivery = "成片相册"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        orderNo = try container.decodeIfPresent(String.self, forKey: .orderNo) ?? ""
        guestPhone = try container.decodeIfPresent(String.self, forKey: .guestPhone) ?? ""
        guestName = try container.decodeIfPresent(String.self, forKey: .guestName) ?? ""
        lookNumber = try container.decodeIfPresent(String.self, forKey: .lookNumber) ?? ""
        packageID = try container.decodeIfPresent(String.self, forKey: .packageID) ?? ""
        lookSnapshot = try container.decodeIfPresent([String: TravelJSONValue].self, forKey: .lookSnapshot) ?? [:]
        packageSnapshot = try container.decodeIfPresent([String: TravelJSONValue].self, forKey: .packageSnapshot) ?? [:]
        bookingMode = try container.decodeIfPresent(String.self, forKey: .bookingMode) ?? TravelBookingMode.solo
        bookingModeLabel = try container.decodeIfPresent(String.self, forKey: .bookingModeLabel) ?? "单人"
        shootDate = try container.decodeIfPresent(String.self, forKey: .shootDate) ?? ""
        session = try container.decodeIfPresent(String.self, forKey: .session) ?? ""
        sessionLabel = try container.decodeIfPresent(String.self, forKey: .sessionLabel) ?? ""
        scenicSpot = try container.decodeIfPresent(String.self, forKey: .scenicSpot) ?? ""
        serviceMode = try container.decodeIfPresent(String.self, forKey: .serviceMode) ?? TravelServiceMode.studioHub.rawValue
        serviceModeLabel = try container.decodeIfPresent(String.self, forKey: .serviceModeLabel) ?? ""
        hotelName = try container.decodeIfPresent(String.self, forKey: .hotelName) ?? ""
        hotelRoomNote = try container.decodeIfPresent(String.self, forKey: .hotelRoomNote) ?? ""
        heightCM = try container.decodeIfPresent(Int.self, forKey: .heightCM) ?? 0
        weightKG = try container.decodeIfPresent(Int.self, forKey: .weightKG) ?? 0
        clothingSize = try container.decodeIfPresent(String.self, forKey: .clothingSize) ?? ""
        basePrice = try container.decodeIfPresent(Int.self, forKey: .basePrice) ?? 0
        addOns = try container.decodeIfPresent([TravelPriceLine].self, forKey: .addOns) ?? []
        addOnsTotal = try container.decodeIfPresent(Int.self, forKey: .addOnsTotal) ?? 0
        totalPrice = try container.decodeIfPresent(Int.self, forKey: .totalPrice) ?? 0
        deliverablesSummary = try container.decodeIfPresent(String.self, forKey: .deliverablesSummary) ?? ""
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? ""
        statusLabel = try container.decodeIfPresent(String.self, forKey: .statusLabel) ?? ""
        studioHubName = try container.decodeIfPresent(String.self, forKey: .studioHubName) ?? ""
        studioHubAddress = try container.decodeIfPresent(String.self, forKey: .studioHubAddress) ?? ""
        partnerShopNote = try container.decodeIfPresent(String.self, forKey: .partnerShopNote) ?? ""
        stylistNote = try container.decodeIfPresent(String.self, forKey: .stylistNote) ?? ""
        shuttleNote = try container.decodeIfPresent(String.self, forKey: .shuttleNote) ?? ""
        meetTime = try container.decodeIfPresent(String.self, forKey: .meetTime) ?? ""
        departTime = try container.decodeIfPresent(String.self, forKey: .departTime) ?? ""
        shootTime = try container.decodeIfPresent(String.self, forKey: .shootTime) ?? ""
        returnTime = try container.decodeIfPresent(String.self, forKey: .returnTime) ?? ""
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt) ?? ""
        timeline = try container.decodeIfPresent([TravelTimelineStep].self, forKey: .timeline) ?? []
        delivery = try container.decodeIfPresent(TravelDeliveryAlbum.self, forKey: .delivery) ?? .empty
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(orderNo, forKey: .orderNo)
        try container.encode(guestPhone, forKey: .guestPhone)
        try container.encode(guestName, forKey: .guestName)
        try container.encode(lookNumber, forKey: .lookNumber)
        try container.encode(packageID, forKey: .packageID)
        try container.encode(lookSnapshot, forKey: .lookSnapshot)
        try container.encode(packageSnapshot, forKey: .packageSnapshot)
        try container.encode(bookingMode, forKey: .bookingMode)
        try container.encode(bookingModeLabel, forKey: .bookingModeLabel)
        try container.encode(shootDate, forKey: .shootDate)
        try container.encode(session, forKey: .session)
        try container.encode(sessionLabel, forKey: .sessionLabel)
        try container.encode(scenicSpot, forKey: .scenicSpot)
        try container.encode(serviceMode, forKey: .serviceMode)
        try container.encode(serviceModeLabel, forKey: .serviceModeLabel)
        try container.encode(hotelName, forKey: .hotelName)
        try container.encode(hotelRoomNote, forKey: .hotelRoomNote)
        try container.encode(heightCM, forKey: .heightCM)
        try container.encode(weightKG, forKey: .weightKG)
        try container.encode(clothingSize, forKey: .clothingSize)
        try container.encode(basePrice, forKey: .basePrice)
        try container.encode(addOns, forKey: .addOns)
        try container.encode(addOnsTotal, forKey: .addOnsTotal)
        try container.encode(totalPrice, forKey: .totalPrice)
        try container.encode(deliverablesSummary, forKey: .deliverablesSummary)
        try container.encode(status, forKey: .status)
        try container.encode(statusLabel, forKey: .statusLabel)
        try container.encode(studioHubName, forKey: .studioHubName)
        try container.encode(studioHubAddress, forKey: .studioHubAddress)
        try container.encode(partnerShopNote, forKey: .partnerShopNote)
        try container.encode(stylistNote, forKey: .stylistNote)
        try container.encode(shuttleNote, forKey: .shuttleNote)
        try container.encode(meetTime, forKey: .meetTime)
        try container.encode(departTime, forKey: .departTime)
        try container.encode(shootTime, forKey: .shootTime)
        try container.encode(returnTime, forKey: .returnTime)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(timeline, forKey: .timeline)
        try container.encode(delivery, forKey: .delivery)
    }

    var lookInfo: TravelLookSnapshot {
        TravelLookSnapshot(dictionary: lookSnapshot)
    }

    var displayLookName: String {
        let name = lookInfo.name
        return name.isEmpty ? "横店旅拍" : name
    }

    var displayImageName: String {
        let image = lookInfo.imageName
        if !image.isEmpty { return image }
        return SampleData.homeRunwayLooks.first { $0.number == lookNumber }?.imageName ?? "look-01"
    }

    var resolvedStatus: TravelOrderStatus? {
        TravelOrderStatus(rawValue: status)
    }

    var displayStatusLabel: String {
        if !statusLabel.isEmpty { return statusLabel }
        return resolvedStatus?.label ?? "待确认"
    }

    var displaySessionLabel: String {
        if !sessionLabel.isEmpty { return sessionLabel }
        return TravelSession(rawValue: session)?.label ?? session
    }

    var displayServiceLabel: String {
        if !serviceModeLabel.isEmpty { return serviceModeLabel }
        return TravelServiceMode(rawValue: serviceMode)?.label ?? serviceMode
    }

    /// 待确认时运营还没排班，即使服务端预填了示例工作室，也先告诉客人顾问正在安排。
    var isAwaitingSchedule: Bool {
        status == TravelOrderStatus.pending.rawValue
    }

    var shootDateLabel: String {
        TravelDateFormat.display(shootDate)
    }
}

struct TravelOrderCreateBody: Encodable {
    let phone: String
    let name: String
    let lookNumber: String
    let packageID: String
    let bookingMode: String
    let shootDate: String
    let session: String
    let scenicSpot: String
    let serviceMode: String
    let hotelName: String
    let hotelRoom: String
    let heightCM: Int
    let weightKG: Int
    let clothingSize: String
    let addOnIDs: [String]

    enum CodingKeys: String, CodingKey {
        case phone = "手机号"
        case name = "姓名"
        case lookNumber = "造型编号"
        case packageID = "套餐编号"
        case bookingMode = "预约模式"
        case shootDate = "拍摄日期"
        case session = "黄金光线场次"
        case scenicSpot = "横店景点"
        case serviceMode = "服务方式"
        case hotelName = "酒店名称"
        case hotelRoom = "房间备注"
        case heightCM = "身高厘米"
        case weightKG = "体重公斤"
        case clothingSize = "服装尺码"
        case addOnIDs = "已选加项"
    }
}

struct TravelAPIHint: Codable {
    let hint: String

    enum CodingKeys: String, CodingKey {
        case hint = "提示"
    }
}

/// 客人端合作地点列表。字段名与服务端中文 JSON 一致。
struct RemotePartnerPlaceList: Decodable {
    let cities: [String]
    let places: [RemotePartnerPlace]

    enum CodingKeys: String, CodingKey {
        case cities = "城市"
        case places = "地点"
    }
}

struct RemotePartnerPlace: Decodable {
    let id: String
    let number: String
    let name: String
    let kind: String
    let city: String
    let rowNote: String
    let imageName: String
    let image: String
    let imageFocusY: Double
    let supportsHotelDelivery: Bool
    let selectableSpots: [String]
    let packageIDs: [String]
    let status: String

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case number = "序号"
        case name = "名称"
        case kind = "合作类型"
        case city = "城市"
        case rowNote = "列表说明"
        case imageName = "图片名"
        case image = "图片"
        case imageFocusY = "图片竖直裁切"
        case supportsHotelDelivery = "是否支持送到酒店"
        case selectableSpots = "可选取景点"
        case packageIDs = "可约套餐编号"
        case status = "合作状态"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        number = try container.decodeIfPresent(String.self, forKey: .number) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? ""
        city = try container.decodeIfPresent(String.self, forKey: .city) ?? ""
        rowNote = try container.decodeIfPresent(String.self, forKey: .rowNote) ?? ""
        imageName = try container.decodeIfPresent(String.self, forKey: .imageName) ?? ""
        image = try container.decodeIfPresent(String.self, forKey: .image) ?? ""
        imageFocusY = try container.decodeIfPresent(Double.self, forKey: .imageFocusY) ?? 0.35
        supportsHotelDelivery = try container.decodeIfPresent(Bool.self, forKey: .supportsHotelDelivery) ?? false
        selectableSpots = try container.decodeIfPresent([String].self, forKey: .selectableSpots) ?? []
        packageIDs = try container.decodeIfPresent([String].self, forKey: .packageIDs) ?? []
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "合作中"
    }

    func asPartnerPlace() -> PartnerPlace? {
        guard let city = PartnerCity(rawValue: city),
              let kind = PartnerPlaceKind(rawValue: kind) else {
            return nil
        }
        let cooperation = PartnerCooperation(rawValue: status) ?? .active
        guard cooperation == .active else { return nil }
        return PartnerPlace(
            id: id,
            city: city,
            number: number,
            kind: kind,
            name: name,
            rowNote: rowNote,
            imageName: imageName,
            imageFocusY: imageFocusY,
            supportsHotelDelivery: supportsHotelDelivery,
            selectableSpots: selectableSpots,
            packageIDs: packageIDs,
            status: cooperation,
            imageURL: image
        )
    }
}

struct RemotePartnerPlaceDetail: Decodable {
    let id: String
    let name: String
    let selectableSpots: [String]
    let supportsHotelDelivery: Bool
    let packages: [RemotePartnerPackageLine]
    let status: String

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case name = "名称"
        case selectableSpots = "可选取景点"
        case supportsHotelDelivery = "是否支持送到酒店"
        case packages = "可约套餐"
        case status = "合作状态"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        selectableSpots = try container.decodeIfPresent([String].self, forKey: .selectableSpots) ?? []
        supportsHotelDelivery = try container.decodeIfPresent(Bool.self, forKey: .supportsHotelDelivery) ?? false
        packages = try container.decodeIfPresent([RemotePartnerPackageLine].self, forKey: .packages) ?? []
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "合作中"
    }

    func asDetail() -> PartnerPlaceDetail? {
        let cooperation = PartnerCooperation(rawValue: status) ?? .active
        guard cooperation == .active else { return nil }
        return PartnerPlaceDetail(
            placeID: id,
            name: name,
            selectableSpots: selectableSpots,
            supportsHotelDelivery: supportsHotelDelivery,
            packages: packages.map { $0.asLine() }
        )
    }
}

struct RemotePartnerPackageLine: Decodable {
    let id: String
    let name: String
    let scene: String
    let startingPrice: Int

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case name = "名称"
        case scene = "适合场景"
        case startingPrice = "起步价"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        scene = try container.decodeIfPresent(String.self, forKey: .scene) ?? ""
        startingPrice = try container.decodeIfPresent(Int.self, forKey: .startingPrice) ?? 0
    }

    func asLine() -> PartnerPlacePackageLine {
        PartnerPlacePackageLine(
            packageID: id,
            name: name,
            scene: scene,
            startingPrice: startingPrice
        )
    }
}

enum TravelDateFormat {
    static func apiString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func display(_ raw: String) -> String {
        let parts = raw.split(separator: "-")
        guard parts.count == 3,
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return raw
        }
        return "\(month) 月 \(day) 日"
    }
}
