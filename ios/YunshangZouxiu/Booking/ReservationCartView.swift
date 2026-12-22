import SwiftUI
import UIKit

/// 预约单。从各页右上角进来，左上角返回回到点进来的那一页。
/// 浏览不用登录。空的时候不预放项目。合计只算项目价格，不含押金。
/// 「去预约下单」打开已有的预约下单页。那一页只能展示一套摘要，项目收成一行带过去。
struct ReservationCartView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let draft: ReservationDraft
    let client: GuestDataAccessing
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @State private var showBooking = false
    @State private var bookingSubject: BookingSubject?
    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?

    init(
        draft: ReservationDraft,
        client: GuestDataAccessing,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenTryOn: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.draft = draft
        self.client = client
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
            header
            if groups.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(groups) { group in
                            groupSection(group)
                        }
                        note
                    }
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
            }
            footer
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .overlay {
            if showBooking, let bookingSubject {
                BookingOrderView(
                    subject: bookingSubject,
                    client: client,
                    draft: draft,
                    onBack: { showBooking = false },
                    onGoHome: {
                        showBooking = false
                        onGoHome()
                    },
                    onOpenPackages: {
                        showBooking = false
                        onOpenPackages()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showBooking)
        .loginCover(pending: $pendingLogin, client: client)
    }

    private var groups: [ReservationCartGroup] {
        SampleData.reservationGroups(selectedIDs: draft.addedIDs, sources: draft.sources)
    }

    private var total: Int {
        groups.reduce(0) { $0 + $1.itemTotal }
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
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 46)
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("预约单"))
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
                Text(L("已加入的项目"))
                    .font(Theme.songti(26))
                    .tracking(2)
                    .foregroundStyle(Theme.title)
            }
            Spacer(minLength: 8)
            Text(Lf("共 %@ 项", String(describing: draft.count)))
                .font(Theme.pingfang(11))
                .foregroundStyle(Theme.hint)
                .padding(.bottom, 5)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 6)
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Text(L("预约单还是空的"))
                .font(Theme.songti(20))
                .tracking(2)
                .foregroundStyle(Theme.title)
            Text(L("在造型清单里点「＋ 加入」或「整套加入」，\n项目会出现在这里。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .multilineTextAlignment(.center)
                .lineSpacing(6)
                .padding(.top, 10)
            Button(action: onGoHome) {
                Text(L("去看走秀"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.buttonBlack)
                    .padding(.horizontal, 28)
                    .frame(height: 44)
                    .background(Theme.background)
                    .clipShape(Capsule())
                    .overlay {
                        Capsule().stroke(Theme.buttonBlack, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .padding(.top, 22)
            .accessibilityHint(L("回到首页走秀"))
            Spacer(minLength: 0)
        }
        .padding(.top, 150)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func groupSection(_ group: ReservationCartGroup) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(L(group.title))
                    .font(Theme.songti(15))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Text(L(group.subtitle))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
                    .padding(.leading, 8)
                Spacer(minLength: 8)
                Text(L(group.sourceLabel))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
            }
            .padding(.bottom, 10)
            .accessibilityElement(children: .combine)

            Rectangle()
                .fill(CartHairline.color)
                .frame(height: 1)

            ForEach(group.items) { item in
                itemRow(item)
                Rectangle()
                    .fill(CartHairline.color)
                    .frame(height: 1)
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 18)
    }

    private func itemRow(_ item: LookListItem) -> some View {
        HStack(alignment: .center, spacing: 14) {
            thumbnail(item)
            VStack(alignment: .leading, spacing: 3) {
                Text(L(item.category))
                    .font(Theme.pingfang(10))
                    .tracking(2)
                    .foregroundStyle(Theme.hint)
                Text(L(item.name))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.body)
                    .lineLimit(1)
                Text(L(item.note))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 10) {
                Text(PriceFormat.yuan(item.price))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.title)
                Button {
                    draft.remove(item.id)
                } label: {
                    Text(L("删除"))
                        .font(Theme.pingfang(11))
                        .tracking(1)
                        .foregroundStyle(Theme.hint)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Lf("删除，%@", String(describing: item.name)))
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
    }

    private func thumbnail(_ item: LookListItem) -> some View {
        ZStack {
            Theme.placeholder
            if let imageName = item.imageName, UIImage(named: imageName) != nil {
                Image(imageName)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(L(item.placeholderText))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(4)
            }
        }
        .frame(width: 56, height: 70)
        .clipped()
        .accessibilityHidden(true)
    }

    private var note: some View {
        Text(L("日期、时段、尺码和配送方式在下一步的预约下单页填写。"))
            .font(Theme.pingfang(11))
            .foregroundStyle(Theme.whisper)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 14)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(Lf("已加入 %@ 项", String(describing: draft.count)))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                Spacer(minLength: 8)
                Text(L("合计"))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                Text(PriceFormat.yuan(total))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                    .padding(.leading, 6)
            }
            checkoutButton
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Theme.background)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(CartHairline.color)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private var checkoutButton: some View {
        let title = Text(L("去预约下单"))
            .font(Theme.pingfang(14))
            .tracking(1)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
        if groups.isEmpty {
            title
                .background(Capsule().fill(Theme.line))
                .accessibilityLabel(L("去预约下单"))
                .accessibilityHint(L("预约单是空的"))
        } else {
            Button(action: openBooking) {
                title
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("打开预约下单"))
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(CartHairline.color)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(ReservationCartTab.allCases) { tab in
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

    private func open(_ tab: ReservationCartTab) {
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

    private func openBooking() {
        guard let subject = BookingSubject.addedItems(groups) else { return }
        bookingSubject = subject
        showBooking = true
    }
}

private enum CartHairline {
    static let color = Color(red: 239 / 255, green: 239 / 255, blue: 236 / 255)
}

private enum ReservationCartTab: String, CaseIterable, Identifiable {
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

extension View {
    /// 把预约单盖在当前这一页上。返回只关掉预约单。
    func reservationCart(
        isPresented: Binding<Bool>,
        draft: ReservationDraft,
        client: GuestDataAccessing,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenTryOn: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) -> some View {
        modifier(
            ReservationCartModifier(
                isPresented: isPresented,
                draft: draft,
                client: client,
                onGoHome: onGoHome,
                onOpenPackages: onOpenPackages,
                onOpenTryOn: onOpenTryOn,
                onOpenOrders: onOpenOrders,
                onOpenProfile: onOpenProfile
            )
        )
    }
}

private struct ReservationCartModifier: ViewModifier {
    @Environment(\.languageRuntime) private var languageRuntime
    @Binding var isPresented: Bool
    let draft: ReservationDraft
    let client: GuestDataAccessing
    let onGoHome: () -> Void
    let onOpenPackages: () -> Void
    let onOpenTryOn: () -> Void
    let onOpenOrders: () -> Void
    let onOpenProfile: () -> Void

    func body(content: Content) -> some View {
        let _ = languageRuntime.revision
        content
            .overlay {
                if isPresented {
                    ReservationCartView(
                        draft: draft,
                        client: client,
                        onBack: { isPresented = false },
                        onGoHome: onGoHome,
                        onOpenPackages: onOpenPackages,
                        onOpenTryOn: onOpenTryOn,
                        onOpenOrders: onOpenOrders,
                        onOpenProfile: onOpenProfile
                    )
                    .transition(.move(edge: .trailing))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: isPresented)
    }
}

#Preview(L("空")) {
    ReservationCartView(
        draft: ReservationDraft(),
        client: SampleGuestDataAccess(),
        onBack: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenTryOn: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}

#Preview(L("已加入")) {
    AddedCartPreview()
}

@MainActor
private struct AddedCartPreview: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let draft: ReservationDraft

    init() {
        let draft = ReservationDraft()
        if let list = SampleData.lookList(number: "02") {
            for item in list.items.prefix(3) {
                draft.toggle(item)
            }
        }
        self.draft = draft
    }

    var body: some View {
        let _ = languageRuntime.revision
        ReservationCartView(
            draft: draft,
            client: SampleGuestDataAccess(),
            onBack: {},
            onGoHome: {},
            onOpenPackages: {},
            onOpenTryOn: {},
            onOpenOrders: {},
            onOpenProfile: {}
        )
    }
}
