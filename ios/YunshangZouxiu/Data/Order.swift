import Foundation

/// 订单状态。顺序就是进度条从左到右的顺序。
enum OrderStatus: String, CaseIterable, Identifiable, Equatable {
    case reserved = "已预约"
    case delivering = "配送中"
    case inUse = "使用中"
    case awaitingReturn = "待归还"
    case completed = "已完成"

    var id: String { rawValue }

    /// 设计图里已完成的订单不画进度。
    var showsProgress: Bool { self != .completed }
}

/// 押金状态。和套餐费用分开记。
enum DepositStatus: String, Equatable {
    case collected = "已收"
    case pendingRefund = "待退还"
    case refunded = "已退还"
    case partiallyDeducted = "部分扣除"
}

/// 配送方式。页面上直接用这几个字。
enum DeliveryMethod: String, Equatable {
    case hotel = "送到酒店"
    case home = "送到家里"
    case storePickup = "到店自取"
}

/// 客人自己的一笔订单。列表看状态和押金，点进去是订单详情。
struct GuestOrder: Identifiable, Equatable {
    var id: String { orderNumber }

    let orderNumber: String
    /// 对应哪一套体验套餐。列表照片用那一套在套餐列表和套餐详情里已经在用的图。
    let packageID: String
    let packageName: String
    let imageName: String
    /// 订单详情上的套餐图。空着就和列表用同一张。
    /// 全套旅拍示例用设计图里的双人实景。不写初始值，否则合成的初始化里没有这一项。
    let detailImageName: String?
    /// 套餐名下面那一行，例如「1 天 · 服装、妆造、发型、跟拍」。
    /// 不写初始值：带初始值的 let 不会进入合成的逐项初始化，调用处就传不进。
    let detailLine: String
    /// 例如「12 月 14 日」。
    let dateLabel: String
    /// 例如「10:00–14:00」或「全天」。
    let timeLabel: String
    /// 例如「M」。
    let size: String
    let delivery: DeliveryMethod
    /// 预约时填的联系人。没记下就传 nil。不写初始值。
    let contactName: String?
    /// 预约时填的地址。没记下就传 nil。不写初始值。
    let address: String?
    /// 套餐费用，人民币元。不含押金。
    let packageFee: Int
    let status: OrderStatus
    /// 押金金额，人民币元。
    let depositAmount: Int
    let depositStatus: DepositStatus
    /// 这次打开应用里刚提交的预约。订单号旁边写「刚刚提交」。原来的示例订单传 false。
    /// 不写初始值：带初始值的 let 不会进入合成的逐项初始化，调用处就传不进 true。
    let justSubmitted: Bool

    /// 设计图上日期、时段和尺码写在同一行，中间用间隔号。
    var scheduleLine: String {
        "\(dateLabel) \(timeLabel) · 尺码 \(size)"
    }
}

/// 订单上没有联系人或地址时，详情页显示哪一句。
enum OrderBookingText {
    /// 订单详情设计图上的占位。只有预约下单的示例本来就是这句，才用它。
    static let designContact = "示例联系人"
    static let designAddress = "示例地址"

    /// 记下了就显示记下的。没记下时，设计图那句和预约下单的示例一致才用设计图，否则用预约下单已经在用的那句。
    /// 不另编一个姓名。
    static func contact(stored: String?) -> String {
        let trimmed = stored?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            return trimmed
        }
        if BookingSample.contactName == designContact {
            return designContact
        }
        return BookingSample.contactName
    }

    static func address(stored: String?) -> String {
        let trimmed = stored?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            return trimmed
        }
        if BookingSample.address == designAddress {
            return designAddress
        }
        return BookingSample.address
    }
}
