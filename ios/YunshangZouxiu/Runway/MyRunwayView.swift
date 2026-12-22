import SwiftUI
import UIKit

/// 我的走秀。从「我的」里的「我的走秀」进入。
/// 左上角返回回到打开它的那一页。只显示当前登录账号保存过的走秀。
/// 右上角预约单打开预约单。数字是当前已加入的项数，和别的页面用同一份。
/// 没有记录时显示空态。封面正中的播放标记只是样子，点了不打开新页面。
/// 可以删除当前账号的这一段。底部五项都在，按设计图都不高亮。点「订单」仍先确认登录。
struct MyRunwayView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?
    @State private var runways: [SavedRunway]?
    @State private var loadFailed = false
    @State private var showReservationCart = false

    init(
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenTryOn: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.client = client
        self.draft = draft
        self.onBack = onBack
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
        .task {
            await load()
        }
        .onChange(of: session.phoneDigits) { _, _ in
            Task { await load() }
        }
        .onChange(of: session.isLoggedIn) { _, _ in
            Task { await load() }
        }
    }

    @ViewBuilder
    private var middle: some View {
        if let runways {
            header(count: runways.count)
            if runways.isEmpty {
                emptyState
            } else {
                ScrollView {
                    grid(runways)
                        .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if loadFailed {
            Text(L("保存过的走秀暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            placeholder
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

    private func header(count: Int) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("我的走秀"))
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
                Text(L("保存过的走秀"))
                    .font(Theme.songti(26))
                    .tracking(2)
                    .foregroundStyle(Theme.title)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            Text(Lf("共 %@ 段", String(describing: count)))
                .font(Theme.pingfang(11))
                .foregroundStyle(Theme.hint)
                .padding(.bottom, 5)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 6)
    }

    private var columns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]
    }

    private func grid(_ items: [SavedRunway]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
            ForEach(items) { item in
                card(item)
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 18)
    }

    /// 设计图画出了播放标记，但没写点了去哪一页。这里不是按钮。
    private func card(_ item: SavedRunway) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            photo(item)
            Text(L(item.title))
                .font(Theme.pingfang(13))
                .tracking(0.5)
                .foregroundStyle(Theme.body)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 8)
            Text(L(item.subtitle))
                .font(Theme.pingfang(11))
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
                .padding(.top, 3)
            Button(L("删除")) {
                Task { await delete(item) }
            }
            .font(Theme.pingfang(12))
            .foregroundStyle(Theme.accent)
            .buttonStyle(.plain)
            .padding(.top, 6)
            .accessibilityHint(L("从当前账号的走秀里删除"))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.title)，\(item.subtitle)")
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text(L(session.isLoggedIn ? "还没有保存过的走秀" : L("登录后可查看自己保存的走秀")))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.secondary)
            Text(L(session.isLoggedIn ? "看完走秀后点「保存」，就会出现在这里。" : L("登录后，保存过的走秀只记在当前账号下。")))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 按设计图的 object-position 裁。scaledToFill 默认居中，对不上设计图上的百分比。
    private func photo(_ item: SavedRunway) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 213)
            .overlay {
                GeometryReader { geo in
                    if let uiImage = UIImage(named: item.imageName) {
                        let placed = MyRunwayCrop.placement(
                            image: uiImage.size,
                            container: geo.size,
                            cropX: CGFloat(item.cropX),
                            cropY: CGFloat(item.cropY)
                        )
                        Image(uiImage: uiImage)
                            .resizable()
                            .frame(width: placed.width, height: placed.height)
                            .position(
                                x: placed.x + placed.width / 2,
                                y: placed.y + placed.height / 2
                            )
                    } else {
                        Theme.placeholder
                    }
                }
            }
            .background(Theme.placeholder)
            .clipped()
            .overlay {
                Circle()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: "play.fill")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Theme.buttonBlack)
                            .offset(x: 2)
                    }
                    .accessibilityHidden(true)
            }
            .accessibilityHidden(true)
    }

    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 18) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(width: 148, height: 28)
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.placeholder)
                    .frame(height: 213)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.placeholder)
                    .frame(height: 213)
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(MyRunwayHairline.color)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(MyRunwayTab.allCases) { tab in
                    Button {
                        open(tab)
                    } label: {
                        Text(L(tab.rawValue))
                            .font(Theme.pingfang(11))
                            .tracking(1)
                            .foregroundStyle(Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 12)
                            .padding(.bottom, 8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L(tab.hint))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func open(_ tab: MyRunwayTab) {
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
    }

    private func load() async {
        loadFailed = false
        do {
            runways = try await client.fetchSavedRunways()
        } catch {
            runways = nil
            loadFailed = true
        }
    }

    private func delete(_ item: SavedRunway) async {
        try? await client.deleteSavedRunway(id: item.id)
        await load()
    }
}

private enum MyRunwayHairline {
    static let color = Color(red: 239 / 255, green: 239 / 255, blue: 236 / 255)
}

private enum MyRunwayCrop {
    struct Placement {
        let width: CGFloat
        let height: CGFloat
        let x: CGFloat
        let y: CGFloat
    }

    /// object-fit: cover，再按 object-position 的百分比对齐。
    static func placement(
        image: CGSize,
        container: CGSize,
        cropX: CGFloat,
        cropY: CGFloat
    ) -> Placement {
        guard image.width > 0, image.height > 0, container.width > 0, container.height > 0 else {
            return Placement(width: max(container.width, 0), height: max(container.height, 0), x: 0, y: 0)
        }
        let scale = max(container.width / image.width, container.height / image.height)
        let width = image.width * scale
        let height = image.height * scale
        return Placement(
            width: width,
            height: height,
            x: (container.width - width) * cropX,
            y: (container.height - height) * cropY
        )
    }
}

private enum MyRunwayTab: String, CaseIterable, Identifiable {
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
            return L("打开我的订单")
        case .profile:
            return L("打开我的")
        }
    }
}

#Preview {
    MyRunwayView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenTryOn: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}
