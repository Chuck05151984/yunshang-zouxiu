import Foundation

/// 1.1b 约拍搭子广场和短信登录的字段名、状态值与 PR #40 服务端完全一致。
/// 页面只显示中文，不把接口路径露给客人。

enum BuddyGroupStatus {
    static let recruiting = "招募中"
    static let full = "已满员"
    static let formed = "已成团"
    static let canceled = "已取消"
}

enum BuddyMemberRole {
    static let initiator = "发起人"
    static let member = "搭子"
}

enum BuddyMemberStatus {
    static let joined = "已加入"
    static let left = "已退出"
}

enum BuddyReviewAccount {
    static let phone = "13800138000"
    static let code = "123456"
}

struct BuddyPriceDetail: Codable, Equatable {
    let soloPrice: Int
    let buddyPrice: Int
    let savings: Int
    let note: String

    enum CodingKeys: String, CodingKey {
        case soloPrice = "单人原价"
        case buddyPrice = "拼拍单人价"
        case savings = "每人立省"
        case note = "说明"
    }

    init(soloPrice: Int, buddyPrice: Int, savings: Int, note: String) {
        self.soloPrice = soloPrice
        self.buddyPrice = buddyPrice
        self.savings = savings
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        soloPrice = try container.decodeIfPresent(Int.self, forKey: .soloPrice) ?? 0
        buddyPrice = try container.decodeIfPresent(Int.self, forKey: .buddyPrice) ?? 0
        savings = try container.decodeIfPresent(Int.self, forKey: .savings) ?? 0
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

struct BuddyShareCard: Codable, Equatable {
    let title: String
    let highlights: [String]
    let slogan: String
    let shareText: String

    enum CodingKeys: String, CodingKey {
        case title = "标题"
        case highlights = "亮点标签"
        case slogan = "招募口令"
        case shareText = "分享文案"
    }

    init(title: String, highlights: [String], slogan: String, shareText: String) {
        self.title = title
        self.highlights = highlights
        self.slogan = slogan
        self.shareText = shareText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        highlights = try container.decodeIfPresent([String].self, forKey: .highlights) ?? []
        slogan = try container.decodeIfPresent(String.self, forKey: .slogan) ?? ""
        shareText = try container.decodeIfPresent(String.self, forKey: .shareText) ?? ""
    }
}

struct BuddyMemberPublic: Codable, Equatable, Identifiable {
    let role: String
    let displayName: String
    let status: String
    let joinedAt: String

    var id: String { role + displayName + joinedAt }

    enum CodingKeys: String, CodingKey {
        case role = "角色"
        case displayName = "脱敏展示名"
        case status = "状态"
        case joinedAt = "加入时间"
    }

    init(role: String, displayName: String, status: String, joinedAt: String) {
        self.role = role
        self.displayName = displayName
        self.status = status
        self.joinedAt = joinedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        role = try container.decodeIfPresent(String.self, forKey: .role) ?? ""
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? ""
        joinedAt = try container.decodeIfPresent(String.self, forKey: .joinedAt) ?? ""
    }
}

struct BuddyGroupCard: Codable, Equatable, Identifiable {
    let id: String
    let groupNo: String
    let initiatorName: String
    let lookNumber: String
    let lookName: String
    let scenicSpot: String
    let shootDate: String
    let session: String
    let sessionLabel: String
    let targetSize: Int
    let currentSize: Int
    let remainSlots: Int
    let buddyPrice: Int
    let savings: Int
    let requirements: String
    let status: String
    let createdAt: String
    let priceDetail: BuddyPriceDetail
    let share: BuddyShareCard

    enum CodingKeys: String, CodingKey {
        case id = "编号"
        case groupNo = "团号"
        case initiatorName = "发起人展示名"
        case lookNumber = "造型编号"
        case lookName = "造型名称"
        case scenicSpot = "横店景点"
        case shootDate = "拍摄日期"
        case session = "黄金光线场次"
        case sessionLabel = "场次名称"
        case targetSize = "目标人数"
        case currentSize = "当前人数"
        case remainSlots = "可拼名额"
        case buddyPrice = "拼拍单人价"
        case savings = "每人立省"
        case requirements = "搭子要求"
        case status = "拼团状态"
        case createdAt = "创建时间"
        case priceDetail = "拼拍价明细"
        case share = "招募海报"
    }

    init(
        id: String,
        groupNo: String,
        initiatorName: String,
        lookNumber: String,
        lookName: String,
        scenicSpot: String,
        shootDate: String,
        session: String,
        sessionLabel: String,
        targetSize: Int,
        currentSize: Int,
        remainSlots: Int,
        buddyPrice: Int,
        savings: Int,
        requirements: String,
        status: String,
        createdAt: String,
        priceDetail: BuddyPriceDetail,
        share: BuddyShareCard
    ) {
        self.id = id
        self.groupNo = groupNo
        self.initiatorName = initiatorName
        self.lookNumber = lookNumber
        self.lookName = lookName
        self.scenicSpot = scenicSpot
        self.shootDate = shootDate
        self.session = session
        self.sessionLabel = sessionLabel
        self.targetSize = targetSize
        self.currentSize = currentSize
        self.remainSlots = remainSlots
        self.buddyPrice = buddyPrice
        self.savings = savings
        self.requirements = requirements
        self.status = status
        self.createdAt = createdAt
        self.priceDetail = priceDetail
        self.share = share
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        groupNo = try container.decodeIfPresent(String.self, forKey: .groupNo) ?? ""
        initiatorName = try container.decodeIfPresent(String.self, forKey: .initiatorName) ?? ""
        lookNumber = try container.decodeIfPresent(String.self, forKey: .lookNumber) ?? ""
        lookName = try container.decodeIfPresent(String.self, forKey: .lookName) ?? ""
        scenicSpot = try container.decodeIfPresent(String.self, forKey: .scenicSpot) ?? ""
        shootDate = try container.decodeIfPresent(String.self, forKey: .shootDate) ?? ""
        session = try container.decodeIfPresent(String.self, forKey: .session) ?? ""
        sessionLabel = try container.decodeIfPresent(String.self, forKey: .sessionLabel) ?? ""
        targetSize = try container.decodeIfPresent(Int.self, forKey: .targetSize) ?? 2
        currentSize = try container.decodeIfPresent(Int.self, forKey: .currentSize) ?? 0
        remainSlots = try container.decodeIfPresent(Int.self, forKey: .remainSlots) ?? max(0, targetSize - currentSize)
        buddyPrice = try container.decodeIfPresent(Int.self, forKey: .buddyPrice) ?? 0
        savings = try container.decodeIfPresent(Int.self, forKey: .savings) ?? 0
        requirements = try container.decodeIfPresent(String.self, forKey: .requirements) ?? ""
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? ""
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        priceDetail = try container.decodeIfPresent(BuddyPriceDetail.self, forKey: .priceDetail)
            ?? BuddyPriceDetail(soloPrice: 0, buddyPrice: buddyPrice, savings: savings, note: "")
        share = try container.decodeIfPresent(BuddyShareCard.self, forKey: .share)
            ?? BuddyShareCard(title: "", highlights: [], slogan: "", shareText: "")
    }

    var displayLookName: String {
        lookName.isEmpty ? "横店约拍" : lookName
    }

    var displayImageName: String {
        SampleData.homeRunwayLooks.first { $0.number == lookNumber }?.imageName ?? "look-01"
    }

    var displaySessionLabel: String {
        if !sessionLabel.isEmpty { return sessionLabel }
        return TravelSession(rawValue: session)?.label ?? session
    }

    var shootDateLabel: String {
        TravelDateFormat.display(shootDate)
    }

    var remainLabel: String {
        if remainSlots <= 0 { return "已满员" }
        return "差 \(remainSlots) 位搭子"
    }

    var requirementTags: [String] {
        let trimmed = requirements.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let parts = trimmed
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "。", with: ",")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if parts.count >= 2 {
            return Array(parts.prefix(3))
        }
        return [trimmed]
    }

    var isRecruiting: Bool {
        status == BuddyGroupStatus.recruiting && remainSlots > 0
    }
}

struct BuddyGroupDetail: Codable, Equatable, Identifiable {
    let card: BuddyGroupCard
    let lookSnapshot: [String: TravelJSONValue]
    let members: [BuddyMemberPublic]
    let meetTime: String
    let studioHub: String
    let studioAddress: String
    let photographer: String
    let shuttleNote: String
    let timeline: [TravelTimelineStep]

    var id: String { card.id }

    enum CodingKeys: String, CodingKey {
        case lookSnapshot = "造型信息"
        case members = "已加入成员"
        case meetTime = "建议到达时间"
        case studioHub = "妆造工作室"
        case studioAddress = "工作室地址"
        case photographer = "摄影师"
        case shuttleNote = "专车接驳安排"
        case timeline = "拍摄日行程"
    }

    init(
        card: BuddyGroupCard,
        lookSnapshot: [String: TravelJSONValue],
        members: [BuddyMemberPublic],
        meetTime: String,
        studioHub: String,
        studioAddress: String,
        photographer: String,
        shuttleNote: String,
        timeline: [TravelTimelineStep]
    ) {
        self.card = card
        self.lookSnapshot = lookSnapshot
        self.members = members
        self.meetTime = meetTime
        self.studioHub = studioHub
        self.studioAddress = studioAddress
        self.photographer = photographer
        self.shuttleNote = shuttleNote
        self.timeline = timeline
    }

    init(from decoder: Decoder) throws {
        card = try BuddyGroupCard(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lookSnapshot = try container.decodeIfPresent([String: TravelJSONValue].self, forKey: .lookSnapshot) ?? [:]
        members = try container.decodeIfPresent([BuddyMemberPublic].self, forKey: .members) ?? []
        meetTime = try container.decodeIfPresent(String.self, forKey: .meetTime) ?? ""
        studioHub = try container.decodeIfPresent(String.self, forKey: .studioHub) ?? ""
        studioAddress = try container.decodeIfPresent(String.self, forKey: .studioAddress) ?? ""
        photographer = try container.decodeIfPresent(String.self, forKey: .photographer) ?? ""
        shuttleNote = try container.decodeIfPresent(String.self, forKey: .shuttleNote) ?? ""
        timeline = try container.decodeIfPresent([TravelTimelineStep].self, forKey: .timeline) ?? []
    }

    func encode(to encoder: Encoder) throws {
        try card.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lookSnapshot, forKey: .lookSnapshot)
        try container.encode(members, forKey: .members)
        try container.encode(meetTime, forKey: .meetTime)
        try container.encode(studioHub, forKey: .studioHub)
        try container.encode(studioAddress, forKey: .studioAddress)
        try container.encode(photographer, forKey: .photographer)
        try container.encode(shuttleNote, forKey: .shuttleNote)
        try container.encode(timeline, forKey: .timeline)
    }

    var lookInfo: TravelLookSnapshot {
        TravelLookSnapshot(dictionary: lookSnapshot)
    }

    var displayImageName: String {
        let image = lookInfo.imageName
        if !image.isEmpty { return image }
        return card.displayImageName
    }

    var shareCopy: String {
        let remote = card.share.shareText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remote.isEmpty {
            if remote.contains("#横店汉服约拍") {
                return remote
            }
            return remote + "\n#横店汉服约拍 #找约拍搭子"
        }
        return BuddySampleData.shareText(for: card)
    }
}

struct BuddyCreateBody: Encodable {
    let phone: String
    let name: String
    let lookNumber: String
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
    let targetSize: Int
    let requirements: String

    enum CodingKeys: String, CodingKey {
        case phone = "手机号"
        case name = "姓名"
        case lookNumber = "造型编号"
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
        case targetSize = "目标人数"
        case requirements = "搭子要求"
    }
}

struct BuddyJoinBody: Encodable {
    let phone: String
    let name: String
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
        case serviceMode = "服务方式"
        case hotelName = "酒店名称"
        case hotelRoom = "房间备注"
        case heightCM = "身高厘米"
        case weightKG = "体重公斤"
        case clothingSize = "服装尺码"
        case addOnIDs = "已选加项"
    }
}

struct BuddyLeaveBody: Encodable {
    let phone: String

    enum CodingKeys: String, CodingKey {
        case phone = "手机号"
    }
}

struct BuddyMutationResult: Codable {
    let group: BuddyGroupDetail
    let order: TravelBookingOrder?
    let hint: String

    enum CodingKeys: String, CodingKey {
        case group = "拼拍团"
        case order = "预约订单"
        case hint = "提示"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        group = try container.decode(BuddyGroupDetail.self, forKey: .group)
        order = try container.decodeIfPresent(TravelBookingOrder.self, forKey: .order)
        hint = try container.decodeIfPresent(String.self, forKey: .hint) ?? ""
    }
}

struct SMSSendBody: Encodable {
    let phone: String

    enum CodingKeys: String, CodingKey {
        case phone = "手机号"
    }
}

struct SMSVerifyBody: Encodable {
    let phone: String
    let code: String

    enum CodingKeys: String, CodingKey {
        case phone = "手机号"
        case code = "验证码"
    }
}

struct SMSSendResult: Codable {
    let result: String
    let validMinutes: Int
    let hint: String
    let testHint: String

    enum CodingKeys: String, CodingKey {
        case result = "发送结果"
        case validMinutes = "有效分钟"
        case hint = "提示"
        case testHint = "测试提示"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        result = try container.decodeIfPresent(String.self, forKey: .result) ?? "验证码已发送"
        validMinutes = try container.decodeIfPresent(Int.self, forKey: .validMinutes) ?? 5
        hint = try container.decodeIfPresent(String.self, forKey: .hint) ?? ""
        testHint = try container.decodeIfPresent(String.self, forKey: .testHint) ?? ""
    }

    var displayHint: String {
        var parts: [String] = []
        if !result.isEmpty { parts.append(result) }
        if validMinutes > 0 { parts.append("\(validMinutes) 分钟内有效") }
        if !hint.isEmpty { parts.append(hint) }
        if !testHint.isEmpty { parts.append(testHint) }
        return parts.joined(separator: "。")
    }
}

struct SMSVerifyResult: Codable {
    let result: String
    let session: String
    let phone: String
    let sessionToken: String
    let nickname: String
    let maskedPhone: String
    let isNewUser: Bool
    let accountID: String

    enum CodingKeys: String, CodingKey {
        case result = "登录结果"
        case session = "登录会话"
        case phone = "手机号"
        case sessionToken = "登录会话令牌"
        case nickname = "昵称"
        case maskedPhone = "脱敏手机号"
        case isNewUser = "是否新用户"
        case accountID = "账号编号"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        result = try container.decodeIfPresent(String.self, forKey: .result) ?? ""
        session = try container.decodeIfPresent(String.self, forKey: .session) ?? ""
        phone = try container.decodeIfPresent(String.self, forKey: .phone) ?? ""
        sessionToken = try container.decodeIfPresent(String.self, forKey: .sessionToken) ?? ""
        nickname = try container.decodeIfPresent(String.self, forKey: .nickname) ?? ""
        maskedPhone = try container.decodeIfPresent(String.self, forKey: .maskedPhone) ?? ""
        isNewUser = try container.decodeIfPresent(Bool.self, forKey: .isNewUser) ?? false
        accountID = try container.decodeIfPresent(String.self, forKey: .accountID) ?? ""
    }

    var token: String {
        if !sessionToken.isEmpty { return sessionToken }
        return session
    }
}

struct GuestRemoteProfile: Codable, Equatable {
    let phone: String
    let maskedPhone: String
    let nickname: String
    let accountID: String

    enum CodingKeys: String, CodingKey {
        case phone = "手机号"
        case maskedPhone = "脱敏手机号"
        case nickname = "昵称"
        case accountID = "账号编号"
    }

    init(phone: String, maskedPhone: String, nickname: String, accountID: String = "") {
        self.phone = phone
        self.maskedPhone = maskedPhone
        self.nickname = nickname
        self.accountID = accountID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        phone = try container.decodeIfPresent(String.self, forKey: .phone) ?? ""
        maskedPhone = try container.decodeIfPresent(String.self, forKey: .maskedPhone) ?? ""
        nickname = try container.decodeIfPresent(String.self, forKey: .nickname) ?? ""
        accountID = try container.decodeIfPresent(String.self, forKey: .accountID) ?? ""
    }
}

struct AppleLoginBody: Encodable {
    let identityToken: String
    let authorizationCode: String
    let nonce: String
    let fullName: String

    enum CodingKeys: String, CodingKey {
        case identityToken = "身份令牌"
        case authorizationCode = "授权码"
        case nonce = "随机数"
        case fullName = "名字"
    }
}

struct ProfileUpdateBody: Encodable {
    let nickname: String

    enum CodingKeys: String, CodingKey {
        case nickname = "昵称"
    }
}

enum GuestProfileIdentity {
    static func defaultNickname(phone: String) -> String {
        if phone == BuddyReviewAccount.phone {
            return "林晚"
        }
        let tail = String(phone.suffix(4))
        return tail.isEmpty ? "云裳客" : "云裳客\(tail)"
    }

    static func resolvedNickname(phone: String, serverNickname: String) -> String {
        let trimmed = serverNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return defaultNickname(phone: phone)
    }

    static func resolvedMaskedPhone(phone: String, serverMasked: String) -> String {
        let trimmed = serverMasked.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return MainlandMobile.masked(phone)
    }
}

enum BuddyPlazaFilter {
    static func query(shootDate: String?, scenicSpot: String?, session: String?) -> String {
        var items: [URLQueryItem] = []
        if let shootDate, !shootDate.isEmpty {
            items.append(URLQueryItem(name: "拍摄日期", value: shootDate))
        }
        if let scenicSpot, !scenicSpot.isEmpty, scenicSpot != "全部" {
            items.append(URLQueryItem(name: "横店景点", value: scenicSpot))
        }
        if let session, !session.isEmpty, session != "全部" {
            items.append(URLQueryItem(name: "黄金光线场次", value: session))
        }
        guard !items.isEmpty else { return "/api/buddy-groups" }
        var components = URLComponents()
        components.queryItems = items
        if let query = components.percentEncodedQuery {
            return "/api/buddy-groups?\(query)"
        }
        return "/api/buddy-groups"
    }
}
