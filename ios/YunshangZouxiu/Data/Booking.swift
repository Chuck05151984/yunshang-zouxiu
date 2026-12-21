import Foundation

/// 设计图上的两个时段。这一版就用这两段，不另编。
enum BookingTimeSlot: String, CaseIterable, Identifiable {
    case morning = "10:00\u{2013}14:00"
    case afternoon = "14:00\u{2013}18:00"

    var id: String { rawValue }
}

/// 服装尺码。设计图上是 S、M、L。
enum ClothingSize: String, CaseIterable, Identifiable {
    case s = "S"
    case m = "M"
    case l = "L"

    var id: String { rawValue }
}

/// 押金示例。和套餐费用分开，不加成一个合计。
enum DepositQuote {
    /// 基础和雅集归在日常，200。旅拍 300。仪式礼服 500。
    static func amount(for package: ExperiencePackage) -> Int {
        switch package.category {
        case .daily:
            return 200
        case .travel:
            return 300
        case .ceremony:
            return 500
        }
    }

    /// 造型没有旅拍这一类。仪式按仪式礼服的示例，其余按基础和雅集。
    static func amount(for lookCategory: RunwayCategory) -> Int {
        lookCategory == .ceremony ? 500 : 200
    }
}

/// 预约下单页打开时要显示的那一套。从套餐、造型或试妆进来，都收成这一份。
struct BookingSubject: Equatable {
    let name: String
    /// 套餐是「4 小时 · 服装、妆造、发型」这种。造型用清单上已有的那一行说明。
    let detailLine: String
    let imageName: String
    /// 套餐费用。已含选中的加项。不含押金。
    let packageFee: Int
    let depositAmount: Int
    /// 有套餐时，底部「试妆」可以选中这一套。造型没有对应套餐时为空。
    let packageID: String?
    let addOns: [PackageAddOn]
    /// 已约满仍可打开这一页看，不能提交。
    let isFullyBooked: Bool
    /// 从造型清单进来时带上造型编号，预约页走 1.1a 横店旅拍单。套餐等入口为空，仍用原来的预约下单。
    let lookNumber: String?

    /// 套餐详情进来：费用是起步价加上已选加项。没选加项就是起步价。
    static func package(_ package: ExperiencePackage, addOns: [PackageAddOn]) -> BookingSubject {
        let extra = addOns.reduce(0) { $0 + $1.price }
        return BookingSubject(
            name: package.name,
            detailLine: "\(package.duration) · \(package.includedLine)",
            imageName: package.imageName,
            packageFee: package.startingPrice + extra,
            depositAmount: DepositQuote.amount(for: package),
            packageID: package.id,
            addOns: addOns,
            isFullyBooked: package.isFullyBooked,
            lookNumber: nil
        )
    }

    /// 造型清单进来：显示这一套造型。费用是整套里还能约的项目加在一起，暂不可约的不算。
    static func look(_ look: RunwayLook, content: LookListContent) -> BookingSubject {
        BookingSubject(
            name: content.name,
            detailLine: content.summaryLine,
            imageName: look.imageName,
            packageFee: content.wholeSetPrice,
            depositAmount: DepositQuote.amount(for: look.category),
            packageID: nil,
            addOns: [],
            isFullyBooked: false,
            lookNumber: look.number
        )
    }

    /// 从预约单进来。预约下单页只画一行摘要，这里收成这一行。
    /// 费用是已加入项目的价格加在一起，不含押金。押金仍按这一套造型的类别单列。
    /// 不止一套时，名称写成「已加入的项目」，押金只用第一套的类别。
    static func addedItems(_ groups: [ReservationCartGroup]) -> BookingSubject? {
        let items = groups.flatMap(\.items)
        guard let first = groups.first, !items.isEmpty else { return nil }
        let fee = items.reduce(0) { $0 + $1.price }
        let name: String
        let detail: String
        if groups.count == 1 {
            name = first.title
            detail = items.map(\.name).joined(separator: "、")
        } else {
            name = "已加入的项目"
            detail = groups.map { "\($0.title) \($0.items.count) 项" }.joined(separator: "、")
        }
        return BookingSubject(
            name: name,
            detailLine: detail,
            imageName: first.imageName,
            packageFee: fee,
            depositAmount: DepositQuote.amount(for: first.category),
            packageID: nil,
            addOns: [],
            isFullyBooked: false,
            lookNumber: groups.count == 1 ? first.id.replacingOccurrences(of: "-package", with: "") : nil
        )
    }

    /// 试妆没选套餐时：名称用这次效果的标题。费用用同一张示例图那套造型的起步价。
    static func tryOn(_ effect: TryOnEffect, looks: [RunwayLook]) -> BookingSubject {
        let look = looks.first { $0.imageName == effect.imageName }
        let detail = effect.lines.map(\.name).joined(separator: " · ")
        return BookingSubject(
            name: effect.title,
            detailLine: detail.isEmpty ? (effect.subtitle ?? effect.title) : detail,
            imageName: effect.imageName,
            packageFee: look?.startingPrice ?? 0,
            depositAmount: look.map { DepositQuote.amount(for: $0.category) } ?? 200,
            packageID: nil,
            addOns: [],
            isFullyBooked: false,
            lookNumber: look?.number
        )
    }
}

/// 设计图上的示例日期，以及联系人、地址的初始文字。
enum BookingSample {
    static let contactName = SampleData.guestProfile.nickname
    static let maskedPhone = SampleData.guestProfile.maskedPhone
    /// 预约下单设计图预填这句，客人可以改。收货地址的第二条示例也用这句。
    static let address = "示例酒店，前台代收"

    /// 设计图写的是 12 月 14 日。已经过去的话，就从今天起选。
    static func defaultDate(now: Date = Date()) -> Date {
        let calendar = Calendar(identifier: .gregorian)
        var parts = DateComponents()
        parts.calendar = calendar
        parts.year = 2026
        parts.month = 12
        parts.day = 14
        let today = calendar.startOfDay(for: now)
        guard let sample = calendar.date(from: parts) else { return today }
        let day = calendar.startOfDay(for: sample)
        return day < today ? today : day
    }

    static func dateLabel(for date: Date) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(month) 月 \(day) 日"
    }

    static var startOfToday: Date {
        Calendar(identifier: .gregorian).startOfDay(for: Date())
    }
}

/// 「提交预约」交出去的内容。第一版不接服务端，调用方仍按这个形状组好。
struct ReservationSubmission: Equatable {
    let subjectName: String
    let packageID: String?
    /// 订单列表用这张图。和预约下单摘要是同一张，不另做照片。
    let imageName: String
    /// 订单详情套餐名下面那一行，和预约下单摘要是同一句。
    /// 不写初始值：带初始值的 let 不会进入合成的逐项初始化，提交时传不进去。
    let detailLine: String
    let addOnNames: [String]
    let date: Date
    let timeLabel: String
    let size: String
    let delivery: DeliveryMethod
    let contactName: String
    let phone: String
    let address: String
    let packageFee: Int
    let depositAmount: Int
}

/// 「提交预约」返回的结果。押金和套餐费用怎么算已经收取，文档没写，这里不另给押金状态。
struct ReservationReceipt: Equatable {
    let orderStatus: OrderStatus
    let packageFee: Int
    let depositAmount: Int
}
