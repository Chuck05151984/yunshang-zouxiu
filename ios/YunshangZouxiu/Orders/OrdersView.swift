import SwiftUI
import UIKit

/// 我的订单。设计图没有返回，所以这里不加返回。
/// 右上角预约单打开预约单。点一笔订单打开这一笔的订单详情，返回回到列表。
/// 看自己的订单要先登录。打开这一页的入口已经拦过。详情不再另加一道登录。
/// 这次打开应用里提交的预约排在原来的三笔示例上面。
/// 底部「我的」打开我的。
struct OrdersView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenProfile: () -> Void

    @State private var filter: OrderListFilter = .all
    @State private var orders: [GuestOrder]?
    @State private var loadFailed = false
    @State private var showTryOn = false
    @State private var showReservationCart = false
    @State private var selectedOrder: GuestOrder?

    init(
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.client = client
        self.draft = draft
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenProfile = onOpenProfile
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            titleRow
                .padding(.top, 16)
            filters
                .padding(.top, 16)
            list
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .overlay {
            if showTryOn {
                TryOnView(
                    presetPackageID: nil,
                    client: client,
                    draft: draft,
                    onBack: { showTryOn = false },
                    onGoHome: onGoHome,
                    onOpenPackages: {
                        showTryOn = false
                        onOpenPackages()
                    },
                    onOpenOrders: { showTryOn = false },
                    onOpenProfile: {
                        showTryOn = false
                        onOpenProfile()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showTryOn)
        .reservationCart(
            isPresented: $showReservationCart,
            draft: draft,
            client: client,
            onGoHome: {
                showReservationCart = false
                onGoHome()
            },
            onOpenPackages: {
                showReservationCart = false
                onOpenPackages()
            },
            onOpenTryOn: {
                showReservationCart = false
                showTryOn = true
            },
            onOpenOrders: {
                showReservationCart = false
            },
            onOpenProfile: {
                showReservationCart = false
                onOpenProfile()
            }
        )
        .overlay {
            if let selectedOrder {
                OrderDetailView(
                    order: selectedOrder,
                    client: client,
                    draft: draft,
                    onBack: { self.selectedOrder = nil },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenProfile: onOpenProfile
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: selectedOrder?.orderNumber)
        .task {
            await load()
        }
    }

    private var visibleOrders: [GuestOrder] {
        guard let orders else { return [] }
        guard let status = filter.status else { return orders }
        return orders.filter { $0.status == status }
    }

    private var countText: String? {
        guard orders != nil else { return nil }
        return Lf("%@ 笔订单", String(describing: visibleOrders.count))
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Theme.accent)
                    .frame(width: 22, height: 22)
                    .overlay {
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white)
                    }
                Text(L("云裳"))
                    .font(Theme.songti(18))
                    .foregroundStyle(Theme.title)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L("云裳"))

            Spacer(minLength: 12)

            Button {
                showReservationCart = true
            } label: {
                HStack(spacing: 6) {
                    Text(L("预约单"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.body)
                    Text("\(draft.count)")
                        .font(Theme.pingfang(11))
                        .foregroundStyle(Color.white)
                        .frame(minWidth: 18, minHeight: 18)
                        .padding(.horizontal, draft.count > 9 ? 4 : 0)
                        .background(Capsule().fill(Theme.buttonBlack))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Lf("预约单 %@", String(describing: draft.count)))
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L("我的订单"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
            Spacer(minLength: 12)
            if let countText {
                Text(L(countText))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, Theme.pageInset)
    }

    /// 设计图上六个状态排成一行，从左到右，当前项下面一条短朱红线。
    private var filters: some View {
        HStack(spacing: 0) {
            ForEach(Array(OrderListFilter.allCases.enumerated()), id: \.element.id) { index, item in
                filterButton(item)
                if index < OrderListFilter.allCases.count - 1 {
                    Spacer(minLength: 4)
                }
            }
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func filterButton(_ item: OrderListFilter) -> some View {
        let selected = filter == item
        return Button {
            filter = item
        } label: {
            VStack(spacing: 6) {
                Text(L(item.rawValue))
                    .font(Theme.pingfang(13))
                    .fontWeight(selected ? .medium : .regular)
                    .foregroundStyle(selected ? Theme.title : Theme.hint)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Rectangle()
                    .fill(selected ? Theme.accent : Color.clear)
                    .frame(width: 18, height: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : .isButton)
    }

    @ViewBuilder
    private var list: some View {
        if orders != nil {
            if visibleOrders.isEmpty {
                Text(L(filter == .all ? "暂时没有订单" : L("这一状态暂时没有订单")))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 24)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(visibleOrders) { order in
                            Button {
                                selectedOrder = order
                            } label: {
                                orderCard(order)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(L("打开订单详情"))
                        }
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if loadFailed {
            Text(L("订单暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            VStack(spacing: 16) {
                ForEach(0 ..< 3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(height: 148)
                        .padding(.horizontal, Theme.pageInset)
                }
            }
            .padding(.top, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// 点整张卡片，打开这一笔的订单详情。
    private func orderCard(_ order: GuestOrder) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Lf("订单号 %@", String(describing: order.orderNumber)))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.hint)
                        .lineLimit(1)
                    if order.justSubmitted {
                        Text(L("刚刚提交"))
                            .font(Theme.pingfang(12))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Spacer(minLength: 8)
                Text(L(order.status.rawValue))
                    .font(Theme.pingfang(13))
                    .fontWeight(.medium)
                    .foregroundStyle(statusColor(order.status))
                    .lineLimit(1)
            }

            HStack(alignment: .top, spacing: 12) {
                orderImage(order)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(order.packageName))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.title)
                        .lineLimit(1)
                    Text(L(order.scheduleLine))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L(order.delivery.rawValue))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                    Text(PriceFormat.yuan(order.packageFee))
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Theme.title)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 12)

            HStack(alignment: .firstTextBaseline) {
                Text(Lf("押金 %@", String(describing: PriceFormat.yuan(order.depositAmount))))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.hint)
                Spacer(minLength: 8)
                Text(L(order.depositStatus.rawValue))
                    .font(Theme.pingfang(13))
                    .fontWeight(.medium)
                    .foregroundStyle(depositColor(order.depositStatus))
            }
            .padding(.top, 14)

            if order.status.showsProgress {
                OrderProgressTrack(status: order.status)
                    .padding(.top, 14)
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// 还在进行的状态用朱红，已完成用深灰。和设计图上三笔的颜色一致。
    private func statusColor(_ status: OrderStatus) -> Color {
        status == .completed ? Theme.secondary : Theme.accent
    }

    /// 设计图里「待退还」是朱红，已经结清的押金状态是灰色。
    private func depositColor(_ status: DepositStatus) -> Color {
        status == .pendingRefund ? Theme.accent : Theme.hint
    }

    @ViewBuilder
    private func orderImage(_ order: GuestOrder) -> some View {
        let width: CGFloat = 84
        let height: CGFloat = 108
        if UIImage(named: order.imageName) != nil {
            Image(order.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height, alignment: .top)
                .clipped()
                .background(Theme.placeholder)
        } else {
            ZStack {
                Theme.placeholder
                Text(L(order.packageName))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
            .frame(width: width, height: height)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(OrdersTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onGoHome()
                        case .packages:
                            onOpenPackages()
                        case .tryOn:
                            showTryOn = true
                        case .orders:
                            break
                        case .profile:
                            onOpenProfile()
                        }
                    } label: {
                        Text(L(tab.rawValue))
                            .font(Theme.pingfang(13))
                            .fontWeight(tab == .orders ? .semibold : .regular)
                            .foregroundStyle(tab == .orders ? Theme.title : Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == .orders ? .isSelected : [])
                    .accessibilityHint(L(tabHint(tab)))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func tabHint(_ tab: OrdersTab) -> String {
        switch tab {
        case .runway:
            return L("回到首页")
        case .packages:
            return L("打开套餐列表")
        case .tryOn:
            return L("打开试妆")
        case .orders:
            return L("当前页面")
        case .profile:
            return L("打开我的")
        }
    }

    private func load() async {
        loadFailed = false
        do {
            orders = try await client.fetchMyOrders()
        } catch {
            orders = nil
            loadFailed = true
        }
    }
}

/// 列表顶上的筛选。和订单状态不是同一个类型：选「全部」时不过滤。
private enum OrderListFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case reserved = "已预约"
    case delivering = "配送中"
    case inUse = "使用中"
    case awaitingReturn = "待归还"
    case completed = "已完成"

    var id: String { rawValue }

    var status: OrderStatus? {
        switch self {
        case .all:
            return nil
        case .reserved:
            return .reserved
        case .delivering:
            return .delivering
        case .inUse:
            return .inUse
        case .awaitingReturn:
            return .awaitingReturn
        case .completed:
            return .completed
        }
    }
}

private enum OrdersTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

/// 五步进度。已经过去的深色，当前朱红，还没到的浅灰。
/// 列表上已完成不画；订单详情仍用这一套，当前停在这一笔自己的状态。
struct OrderProgressTrack: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let status: OrderStatus

    private var steps: [OrderStatus] { OrderStatus.allCases }

    private var currentIndex: Int {
        steps.firstIndex(of: status) ?? 0
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, _ in
                    ZStack {
                        HStack(spacing: 0) {
                            lineSegment(leftColor(index))
                            lineSegment(rightColor(index))
                        }
                        .frame(maxWidth: .infinity)
                        Circle()
                            .fill(dotColor(index))
                            .frame(width: 7, height: 7)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 10)
                }
            }

            HStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    Text(L(step.rawValue))
                        .font(Theme.pingfang(11))
                        .foregroundStyle(markerColor(index))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Lf("进度 %@", String(describing: status.rawValue)))
    }

    /// 线从这一格中心接到下一格中心，圆点盖在正中间。
    private func lineSegment(_ color: Color) -> some View {
        Rectangle()
            .fill(color)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }

    private func leftColor(_ index: Int) -> Color {
        guard index > 0 else { return Color.clear }
        return index <= currentIndex ? Theme.title : Theme.line
    }

    private func rightColor(_ index: Int) -> Color {
        guard index < steps.count - 1 else { return Color.clear }
        return index < currentIndex ? Theme.title : Theme.line
    }

    private func tone(_ index: Int) -> Color {
        if index < currentIndex { return Theme.title }
        if index == currentIndex { return Theme.accent }
        return Theme.hint
    }

    /// 还没到的圆点用更淡的灰。
    private func dotColor(_ index: Int) -> Color {
        index > currentIndex ? Theme.whisper : tone(index)
    }

    private func markerColor(_ index: Int) -> Color {
        tone(index)
    }
}

#Preview {
    OrdersView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onGoHome: {},
        onOpenPackages: {},
        onOpenProfile: {}
    )
}
