import SwiftUI
import UIKit

/// 订单详情。从我的订单点一笔进来，左上角返回回到列表。
/// 看订单已经在列表入口拦过登录，这里不再加一道。
/// 右上角预约单打开预约单，数字是当前已加入的项数。刚打开是 0。
/// 没有取消、支付、客服。多种扣除原因怎么合计，这里不写。
struct OrderDetailView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let order: GuestOrder
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenProfile: () -> Void

    @State private var showTryOn = false
    @State private var showReservationCart = false

    init(
        order: GuestOrder,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.order = order
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenProfile = onOpenProfile
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 0) {
                    header
                    progress
                    packageRow
                    bookingSection
                    feeSection
                }
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                onBack()
            },
            onOpenProfile: {
                showReservationCart = false
                onOpenProfile()
            }
        )
    }

    private var topBar: some View {
        ZStack {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Theme.accent)
                    .frame(width: 24, height: 24)
                    .overlay {
                        Text(L("云"))
                            .font(Theme.songti(16))
                            .foregroundStyle(Color.white)
                    }
                Text(L("云裳"))
                    .font(Theme.songti(15))
                    .tracking(3)
                    .foregroundStyle(Theme.title)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L("云裳"))

            HStack(spacing: 0) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(Theme.title)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("返回"))

                Spacer(minLength: 0)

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
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 46)
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("订单详情"))
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
                Text(L(order.status.rawValue))
                    .font(Theme.songti(26))
                    .tracking(2)
                    .foregroundStyle(statusColor(order.status))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            Text(Lf("订单号 %@", String(describing: order.orderNumber)))
                .font(Theme.pingfang(11))
                .tracking(0.5)
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.bottom, 5)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 6)
    }

    /// 和订单列表同一套进度：已经过去的深色，当前朱红，还没到的浅灰。
    /// 已完成在列表里不画。详情这一页始终留着这五步，当前停在这一笔自己的状态。
    private var progress: some View {
        OrderProgressTrack(status: order.status)
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 16)
            .padding(.bottom, 14)
            .overlay(alignment: .bottom) {
                insetHairline
            }
    }

    private var packageRow: some View {
        HStack(alignment: .center, spacing: 12) {
            packageImage
            VStack(alignment: .leading, spacing: 5) {
                Text(L(order.packageName))
                    .font(Theme.songti(18))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if !order.detailLine.isEmpty {
                    Text(L(order.detailLine))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.hint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(PriceFormat.yuan(order.packageFee))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.title)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            insetHairline
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L(packageLabel))
    }

    private var packageLabel: String {
        let price = PriceFormat.yuan(order.packageFee)
        if order.detailLine.isEmpty {
            return "\(order.packageName)，\(price)"
        }
        return "\(order.packageName)，\(order.detailLine)，\(price)"
    }

    /// 全套旅拍示例的详情图是设计图里的双人实景，按 object-position 50% 36% 裁。
    /// 没另给详情图时，和列表用同一张，靠上裁进 72×90。
    @ViewBuilder
    private var packageImage: some View {
        let width: CGFloat = 72
        let height: CGFloat = 90
        if let name = order.detailImageName {
            DramaPhoto(
                imageName: name,
                focusX: 0.50,
                focusY: 0.36,
                width: width,
                height: height,
                fallback: order.packageName
            )
        } else if UIImage(named: order.imageName) != nil {
            Image(order.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height, alignment: .top)
                .clipped()
                .background(Theme.placeholder)
                .accessibilityHidden(true)
        } else {
            ZStack {
                Theme.placeholder
                Text(L(order.packageName))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(4)
            }
            .frame(width: width, height: height)
            .accessibilityHidden(true)
        }
    }

    private var bookingSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L("预约信息"))
                .padding(.bottom, 2)
            field(L("日期"), order.dateLabel)
            field(L("时段"), order.timeLabel)
            field(L("尺码"), order.size)
            field(L("配送方式"), order.delivery.rawValue)
            field(L("联系人"), OrderBookingText.contact(stored: order.contactName))
            field(L("地址"), OrderBookingText.address(stored: order.address), showsDivider: false)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 12)
    }

    private var feeSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L("费用与押金"))
                .padding(.top, 8)
                .padding(.bottom, 4)
            feeLine(L("套餐费用"), amount: order.packageFee)
            depositLine
            Text(L("押金与套餐费用分开收取。衣服归还并检查后，按情况退还。"))
                .font(Theme.pingfang(11))
                .foregroundStyle(Theme.hint)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.pageInset)
        .overlay(alignment: .top) {
            insetHairline
        }
        .padding(.top, 12)
    }

    private var depositLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(L("押金"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 8)
            Text(PriceFormat.yuan(order.depositAmount))
                .font(Theme.pingfang(14))
                .fontWeight(.medium)
                .foregroundStyle(Theme.title)
            Text(L(order.depositStatus.rawValue))
                .font(Theme.pingfang(12))
                .foregroundStyle(depositColor(order.depositStatus))
                .padding(.leading, 8)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(OrderDetailHairline.color)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(OrderDetailTab.allCases) { tab in
                    Button {
                        open(tab)
                    } label: {
                        Text(L(tab.rawValue))
                            .font(Theme.pingfang(11))
                            .tracking(1)
                            .foregroundStyle(tab == .orders ? Theme.title : Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 12)
                            .padding(.bottom, 8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == .orders ? .isSelected : [])
                    .accessibilityHint(L(tab.hint))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func open(_ tab: OrderDetailTab) {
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
    }

    /// 还在进行的状态用朱红，已完成用深灰。和订单列表上的颜色一致。
    private func statusColor(_ status: OrderStatus) -> Color {
        status == .completed ? Theme.secondary : Theme.accent
    }

    /// 「待退还」是朱红，已经结清的押金状态是灰色。和订单列表一致。
    private func depositColor(_ status: DepositStatus) -> Color {
        status == .pendingRefund ? Theme.accent : Theme.hint
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(L(title))
            .font(Theme.pingfang(12))
            .tracking(1)
            .foregroundStyle(Theme.hint)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field(_ label: String, _ value: String, showsDivider: Bool = true) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(L(label))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
                .frame(width: 64, alignment: .leading)
            Spacer(minLength: 8)
            Text(L(value))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.body)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            if showsDivider {
                Rectangle()
                    .fill(OrderDetailHairline.color)
                    .frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func feeLine(_ label: String, amount: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(L(label))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 8)
            Text(PriceFormat.yuan(amount))
                .font(Theme.pingfang(14))
                .fontWeight(.medium)
                .foregroundStyle(Theme.title)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    private var insetHairline: some View {
        Rectangle()
            .fill(OrderDetailHairline.color)
            .frame(height: 1)
            .padding(.horizontal, Theme.pageInset)
    }
}

private enum OrderDetailHairline {
    static let color = Color(red: 239 / 255, green: 239 / 255, blue: 236 / 255)
}

private enum OrderDetailTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }

    var hint: String {
        switch self {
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
}

#Preview {
    OrderDetailView(
        order: SampleData.myOrders.first { $0.orderNumber == "YS2026120803" } ?? SampleData.myOrders[0],
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenProfile: {}
    )
}
