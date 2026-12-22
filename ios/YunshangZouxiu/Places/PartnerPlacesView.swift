import SwiftUI
import UIKit

/// 合作地点。从首页菜单「合作地点」进来，浏览不用登录。左上角返回回到首页。
/// 切换城市留在本页。点一行或「查看」只选中该地点，下方换成这一处的景点和可约套餐，不新开页面。
/// 套餐行按设计图没有「查看」，不跳转。右上角预约单打开预约单。
/// 底部五项按仪式专区接通。这一页按设计图，五项都不高亮。
struct PartnerPlacesView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @State private var city: PartnerCity = .hangzhou
    @State private var places: [PartnerPlace]?
    @State private var selectedID: String?
    @State private var detail: PartnerPlaceDetail?
    @State private var loadFailed = false
    @State private var detailFailed = false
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
                .padding(.top, 4)
            filters
                .padding(.top, 12)
            middle
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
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
        .task(id: city) {
            await loadPlaces()
        }
        .task(id: selectedID) {
            await loadDetail()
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
            Text(L("合作地点"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L("到了就能穿上拍。"))
                .font(Theme.songti(26))
                .tracking(2)
                .foregroundStyle(Theme.title)
                .padding(.top, 4)
            Text(L("按城市看合作的景区、酒店和旅拍点。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var filters: some View {
        HStack(alignment: .bottom, spacing: 22) {
            ForEach(PartnerCity.allCases) { item in
                cityButton(item)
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

    private func cityButton(_ item: PartnerCity) -> some View {
        let selected = city == item
        return Button {
            selectCity(item)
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
    private var middle: some View {
        if let places {
            if places.isEmpty {
                Text(L("这一城暂时没有合作地点"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 24)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(places) { place in
                            placeRow(place)
                        }
                        detailBlock
                    }
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if loadFailed {
            Text(L("合作地点暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            VStack(spacing: 12) {
                ForEach(0 ..< 3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(height: 76)
                        .padding(.horizontal, Theme.pageInset)
                }
            }
            .padding(.top, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func placeRow(_ place: PartnerPlace) -> some View {
        let selected = selectedID == place.id
        return Button {
            selectPlace(place)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                placeImage(place)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(place.number)\u{3000}\(place.kind.rawValue)")
                        .font(Theme.pingfang(11))
                        .tracking(1)
                        .foregroundStyle(Theme.hint)
                    Text(L(place.name))
                        .font(Theme.songti(17))
                        .tracking(1)
                        .foregroundStyle(Theme.title)
                        .padding(.top, 2)
                    Text(L(place.rowNote))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                        .padding(.top, 3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L(selected ? "已选" : L("查看")))
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.accent)
                    .fixedSize()
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                    .padding(.horizontal, Theme.pageInset)
            }
        }
        .buttonStyle(PlacePressStyle())
        .accessibilityHint(L("选中这个地点"))
        .accessibilityAddTraits(selected ? .isSelected : AccessibilityTraits())
    }

    @ViewBuilder
    private func placeImage(_ place: PartnerPlace) -> some View {
        let width: CGFloat = 64
        let height: CGFloat = 76
        if let image = UIImage(named: place.imageName), image.size.width > 0, image.size.height > 0 {
            let scale = max(width / image.size.width, height / image.size.height)
            let scaledWidth = image.size.width * scale
            let scaledHeight = image.size.height * scale
            // 水平居中。竖直和设计图 object-position 一样：这个百分比的点对齐相框上同一个百分比。
            let offsetY = (height - scaledHeight) * (CGFloat(place.imageFocusY) - 0.5)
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
                Text(L(place.name))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(4)
            }
            .frame(width: width, height: height)
        }
    }

    @ViewBuilder
    private var detailBlock: some View {
        if let detail {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("已选地点"))
                    .font(Theme.pingfang(11))
                    .tracking(2)
                    .foregroundStyle(Theme.hint)
                Text(L(detail.name))
                    .font(Theme.songti(18))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .padding(.top, 4)
                Text(L(metaText(detail)))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                // 设计图上套餐行没有「查看」。价格只展示，不打开套餐详情。
                ForEach(detail.packages) { line in
                    packageRow(line)
                }
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if detailFailed {
            Text(L("这个地点暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.pageInset)
                .padding(.top, 16)
        }
    }

    private func metaText(_ detail: PartnerPlaceDetail) -> String {
        var lines: [String] = []
        if !detail.selectableSpots.isEmpty {
            lines.append(Lf("可选取景点：%@", String(describing: detail.selectableSpots.joined(separator: "、"))))
        }
        lines.append(detail.supportsHotelDelivery ? L("送到酒店：支持") : L("送到酒店：不支持"))
        return lines.joined(separator: "\n")
    }

    private func packageRow(_ line: PartnerPlacePackageLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(L(line.name))
                .font(Theme.songti(15))
                .tracking(1)
                .foregroundStyle(Theme.title)
            Text(L(line.scene))
                .font(Theme.pingfang(11))
                .foregroundStyle(Theme.hint)
                .padding(.leading, 8)
            Spacer(minLength: 12)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(PriceFormat.yuan(line.startingPrice))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.title)
                Text(L("起"))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                    .padding(.leading, 2)
            }
            .fixedSize()
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(PlaceTab.allCases) { tab in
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

    private func tabHint(_ tab: PlaceTab) -> String {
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

    private func selectCity(_ item: PartnerCity) {
        guard city != item else { return }
        city = item
        places = nil
        selectedID = nil
        detail = nil
        loadFailed = false
        detailFailed = false
    }

    private func selectPlace(_ place: PartnerPlace) {
        guard selectedID != place.id else { return }
        detail = nil
        detailFailed = false
        selectedID = place.id
    }

    private func loadPlaces() async {
        let requested = city
        loadFailed = false
        detailFailed = false
        let loaded: [PartnerPlace]
        do {
            loaded = try await client.fetchPartnerPlaces(city: requested)
        } catch {
            guard !Task.isCancelled, requested == city else { return }
            places = nil
            selectedID = nil
            detail = nil
            loadFailed = true
            return
        }
        guard !Task.isCancelled, requested == city else { return }
        guard let first = loaded.first else {
            places = loaded
            selectedID = nil
            detail = nil
            return
        }
        do {
            let loadedDetail = try await client.fetchPartnerPlaceDetail(id: first.id)
            guard !Task.isCancelled, requested == city else { return }
            places = loaded
            detail = loadedDetail
            selectedID = first.id
        } catch {
            guard !Task.isCancelled, requested == city else { return }
            places = loaded
            detail = nil
            detailFailed = true
            selectedID = first.id
        }
    }

    private func loadDetail() async {
        guard let selectedID else { return }
        if detail?.placeID == selectedID { return }
        let requested = selectedID
        do {
            let loaded = try await client.fetchPartnerPlaceDetail(id: requested)
            guard !Task.isCancelled, requested == self.selectedID else { return }
            detail = loaded
            detailFailed = false
        } catch {
            guard !Task.isCancelled, requested == self.selectedID else { return }
            detail = nil
            detailFailed = true
        }
    }
}

/// 这一页的底部五项。按设计图，没有当前项。
private enum PlaceTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

private struct PlacePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.45 : 1)
    }
}

#Preview {
    PartnerPlacesView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onGoHome: {},
        onOpenPackages: {},
        onOpenTryOn: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}
