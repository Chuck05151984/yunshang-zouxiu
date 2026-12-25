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

/// 客人自己的一笔订单。列表上要能看完状态和押金，这一版没有订单详情。
struct GuestOrder: Identifiable, Equatable {
    var id: String { orderNumber }

    let orderNumber: String
    /// 对应哪一套体验套餐。照片用那一套已经在列表和详情里用的图。
    let packageID: String
    let packageName: String
    let imageName: String
    /// 例如「12 月 14 日」。
    let dateLabel: String
    /// 例如「10:00–14:00」或「全天」。
    let timeLabel: String
    /// 例如「M」。
    let size: String
    let delivery: DeliveryMethod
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
