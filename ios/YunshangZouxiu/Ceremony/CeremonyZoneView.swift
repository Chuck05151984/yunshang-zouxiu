import SwiftUI
import UIKit

/// 仪式专区。从首页菜单「仪式专区」进来，浏览不用登录。左上角返回回到首页。
/// 筛选只改本页列表。婚服、成人礼、节日的「查看」都打开已有的仪式礼服套餐详情，返回回到这里。
/// 「预约咨询」打开已有的预约下单，带上仪式礼服，不加项。返回回到这里。
/// 底部五项按其他页面接通。这一页按设计图，五项都不高亮。
struct CeremonyZoneView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @State private var filter: CeremonyListFilter = .all
    @State private var offerings: [CeremonyOffering]?
    @State private var loadFailed = false
    @State private var openedPackageID: String?
    @State private var showBooking = false
    @State private var bookingSubject: BookingSubject?
    @State private var isOpeningBooking = false
    @State private var showReservationCart = false
    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?

    init(
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenTryOn: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.client = client
        self.draft = draft
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenTryOn = onOpenTryOn
        self.onOpenOrders = onOpenOrders
        self.onOpenProfile = onOpenProfile
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            header
                .padding(.top, 6)
            filters
                .padding(.top, 14)
            list
            consultButton
                .padding(.top, 12)
                .padding(.bottom, 12)
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .overlay {
            if let openedPackageID {
                PackageDetailView(
                    packageID: openedPackageID,
                    client: client,
                    draft: draft,
                    onBack: { self.openedPackageID = nil },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: openedPackageID)
        .overlay {
            if showBooking, let bookingSubject {
                BookingOrderView(
                    subject: bookingSubject,
                    client: client,
                    draft: draft,
                    onBack: { showBooking = false },
                    onGoHome: onGoHome,
                    onOpenPackages: {
                        showBooking = false
                        onOpenPackages()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showBooking)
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
                onOpenTryOn()
            },
            onOpenOrders: {
                showReservationCart = false
                onOpenOrders()
            },
            onOpenProfile: {
                showReservationCart = false
                onOpenProfile()
            }
        )
        .loginCover(pending: $pendingLogin, client: client)
        .task(id: filter) {
            await load()
        }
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
                Button(action: onGoHome) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.title)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("返回"))

                Spacer()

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
        .frame(height: 44)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("仪式专区"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("重要的日子，"))
                Text(L("穿成一场仪式。"))
            }
            .font(Theme.songti(26))
            .tracking(2)
            .foregroundStyle(Theme.title)
            .padding(.top, 4)
            Text(L("婚服、成人礼和节日的高价款、定制款。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var filters: some View {
        HStack(alignment: .bottom, spacing: 22) {
            ForEach(CeremonyListFilter.allCases) { item in
                filterButton(item)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.pageInset)
        .background(alignment: .bottom) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
        }
    }

    private func filterButton(_ item: CeremonyListFilter) -> some View {
        let selected = filter == item
        return Button {
            filter = item
        } label: {
            Text(L(item.rawValue))
                .font(Theme.pingfang(13))
                .foregroundStyle(selected ? Theme.title : Theme.hint)
                .padding(.bottom, 9)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(selected ? Theme.accent : Color.clear)
                        .frame(height: 1.5)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : .isButton)
    }

    @ViewBuilder
    private var list: some View {
        if let offerings {
            if offerings.isEmpty {
                Text(L("这一类暂时没有礼服"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 24)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(offerings) { offering in
                            offeringRow(offering)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if loadFailed {
            Text(L("仪式专区暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            VStack(spacing: 12) {
                ForEach(0 ..< 3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(height: 112)
                        .padding(.horizontal, Theme.pageInset)
                }
            }
            .padding(.top, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func offeringRow(_ offering: CeremonyOffering) -> some View {
        HStack(alignment: .top, spacing: 14) {
            offeringImage(offering)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(offering.number)\u{3000}\(offering.zone.rawValue)")
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
                Text(L(offering.name))
                    .font(Theme.songti(18))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .padding(.top, 3)
                Text(L(offering.detail))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
                    .padding(.top, 5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .top)
            .overlay(alignment: .bottom) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(PriceFormat.yuan(offering.startingPrice))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.title)
                    Text(L("起"))
                        .font(Theme.pingfang(11))
                        .foregroundStyle(Theme.hint)
                        .padding(.leading, 2)
                    Spacer(minLength: 8)
                    viewMark(offering)
                }
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)
        }
        .accessibilityElement(children: .contain)
    }

    /// 三行都打开已有的仪式礼服详情，和婚服那一行一样。没有套餐编号时只显示「查看」，不新做页面。
    @ViewBuilder
    private func viewMark(_ offering: CeremonyOffering) -> some View {
        if let packageID = offering.packageID {
            Button {
                openedPackageID = packageID
            } label: {
                Text(L("查看"))
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.accent)
                    .padding(.vertical, 8)
                    .padding(.leading, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(CeremonyPressStyle())
            .accessibilityLabel(Lf("查看%@", String(describing: offering.name)))
            .accessibilityHint(L("打开套餐详情"))
        } else {
            Text(L("查看"))
                .font(Theme.pingfang(11))
                .tracking(1)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func offeringImage(_ offering: CeremonyOffering) -> some View {
        let width: CGFloat = 92
        let height: CGFloat = 112
        if let image = UIImage(named: offering.imageName), image.size.width > 0, image.size.height > 0 {
            let scale = max(width / image.size.width, height / image.size.height)
            let scaledWidth = image.size.width * scale
            let scaledHeight = image.size.height * scale
            // 水平居中。竖直和设计图 object-position 一样：这个百分比的点对齐相框上同一个百分比。
            let offsetY = (height - scaledHeight) * (CGFloat(offering.imageFocusY) - 0.5)
            Color.clear
                .frame(width: width, height: height)
                .overlay {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: scaledWidth, height: scaledHeight)
                        .offset(y: offsetY)
                }
                .clipped()
                .background(Theme.placeholder)
                .accessibilityHidden(true)
        } else {
            ZStack {
                Theme.placeholder
                Text(L(offering.name))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
            .frame(width: width, height: height)
        }
    }

    private var consultButton: some View {
        Button {
            Task { await openConsult() }
        } label: {
            Text(L("预约咨询"))
                .font(Theme.pingfang(15))
                .tracking(2)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Theme.pageInset)
        .accessibilityLabel(L("预约咨询"))
        .accessibilityHint(L("打开预约下单"))
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(CeremonyTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onGoHome()
                        case .packages:
                            onOpenPackages()
                        case .tryOn:
                            onOpenTryOn()
                        case .orders:
                            LoginGate.enter(session: session, pending: $pendingLogin) {
                                onOpenOrders()
                            }
                        case .profile:
                            onOpenProfile()
                        }
                    } label: {
                        Text(L(tab.rawValue))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L(tabHint(tab)))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func tabHint(_ tab: CeremonyTab) -> String {
        switch tab {
        case .runway:
            return L("回到首页")
        case .packages:
            return L("打开套餐列表")
        case .tryOn:
            return L("打开试妆")
        case .orders:
            return L("打开我的订单")
        case .profile:
            return L("打开我的")
        }
    }

    /// 和剧集详情的「预约这套」一样：带上仪式礼服，不加项。
    /// 返回时只收起预约下单，仪式专区还在下面。
    private func openConsult() async {
        guard !isOpeningBooking else { return }
        isOpeningBooking = true
        defer { isOpeningBooking = false }
        guard let detail = try? await client.fetchExperiencePackage(id: CeremonyOffering.sharedPackageID) else { return }
        bookingSubject = .package(detail.package, addOns: [])
        showBooking = true
    }

    private func load() async {
        let requested = filter
        loadFailed = false
        do {
            let loaded = try await client.fetchCeremonyOfferings(zone: requested.zone)
            guard requested == filter else { return }
            offerings = loaded
        } catch {
            guard requested == filter else { return }
            offerings = nil
            loadFailed = true
        }
    }
}

/// 顶上的四个字。选「全部」时不向接口传专区。
private enum CeremonyListFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case wedding = "婚服"
    case comingOfAge = "成人礼"
    case festival = "节日"

    var id: String { rawValue }

    var zone: CeremonyZone? {
        switch self {
        case .all:
            return nil
        case .wedding:
            return .wedding
        case .comingOfAge:
            return .comingOfAge
        case .festival:
            return .festival
        }
    }
}

/// 这一页的底部五项。按设计图，没有当前项。
private enum CeremonyTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

private struct CeremonyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.45 : 1)
    }
}

#Preview {
    CeremonyZoneView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onGoHome: {},
        onOpenPackages: {},
        onOpenTryOn: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}
