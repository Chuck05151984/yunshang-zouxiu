import SwiftUI
import UIKit

/// 套餐列表。从首页菜单「套餐」进来，左上角返回或底部「走秀」回到首页。
/// 点卡片或「查看」打开这一套的详情。底部「试妆」打开试妆页，返回回到列表。
/// 底部「订单」未登录时先打开登录页，登录后进入我的订单。底部「我的」不要求登录。右上角预约单打开预约单。
struct PackageListView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void

    @State private var filter: PackageListFilter = .all
    @State private var packages: [ExperiencePackage]?
    @State private var loadFailed = false
    @State private var openedPackageID: String?
    @State private var showTryOn = false
    @State private var showOrders = false
    @State private var showProfile = false
    @State private var showReservationCart = false
    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?

    init(client: GuestDataAccessing, draft: ReservationDraft, onBack: @escaping () -> Void) {
        self.client = client
        self.draft = draft
        self.onBack = onBack
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            titleRow
                .padding(.top, 18)
            filters
                .padding(.top, 18)
            list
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
                    onGoHome: onBack,
                    onOpenPackages: { self.openedPackageID = nil }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: openedPackageID)
        .overlay {
            if showTryOn {
                TryOnView(
                    presetPackageID: nil,
                    client: client,
                    draft: draft,
                    onBack: { showTryOn = false },
                    onGoHome: onBack,
                    onOpenPackages: { showTryOn = false },
                    onOpenOrders: {
                        LoginGate.enter(session: session, pending: $pendingLogin) {
                            showTryOn = false
                            showOrders = true
                        }
                    },
                    onOpenProfile: {
                        showTryOn = false
                        showProfile = true
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showTryOn)
        .overlay {
            if showOrders {
                OrdersView(client: client, draft: draft, onGoHome: {
                    onBack()
                }, onOpenPackages: {
                    showOrders = false
                }, onOpenProfile: {
                    showOrders = false
                    showProfile = true
                })
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showOrders)
        .overlay {
            if showProfile {
                ProfileView(client: client, draft: draft, onGoHome: {
                    onBack()
                }, onOpenPackages: {
                    showProfile = false
                }, onOpenOrders: {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        showProfile = false
                        showOrders = true
                    }
                })
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showProfile)
        .reservationCart(
            isPresented: $showReservationCart,
            draft: draft,
            client: client,
            onGoHome: {
                showReservationCart = false
                onBack()
            },
            onOpenPackages: {
                showReservationCart = false
            },
            onOpenTryOn: {
                showReservationCart = false
                showTryOn = true
            },
            onOpenOrders: {
                showReservationCart = false
                showOrders = true
            },
            onOpenProfile: {
                showReservationCart = false
                showProfile = true
            }
        )
        .loginCover(pending: $pendingLogin, client: client)
        .task(id: filter) {
            await load()
        }
    }

    private var summaryText: String {
        guard let packages else { return L("到店换装") }
        return Lf("%@ 个套餐 · 到店换装", String(describing: packages.count))
    }

    private var topBar: some View {
        ZStack {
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
            .accessibilityHidden(true)

            HStack(spacing: 0) {
                Button(action: onBack) {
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

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L("体验套餐"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
            Spacer(minLength: 12)
            Text(L(summaryText))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private var filters: some View {
        HStack(spacing: 22) {
            ForEach(PackageListFilter.allCases) { item in
                filterButton(item)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func filterButton(_ item: PackageListFilter) -> some View {
        let selected = filter == item
        return Button {
            filter = item
        } label: {
            VStack(spacing: 6) {
                Text(L(item.rawValue))
                    .font(Theme.pingfang(14))
                    .fontWeight(selected ? .medium : .regular)
                    .foregroundStyle(selected ? Theme.title : Theme.hint)
                Rectangle()
                    .fill(selected ? Theme.accent : Color.clear)
                    .frame(width: 22, height: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : .isButton)
    }

    @ViewBuilder
    private var list: some View {
        if let packages {
            if packages.isEmpty {
                Text(L("暂时没有可预约的套餐"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 24)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(packages.enumerated()), id: \.element.id) { index, package in
                            packageCard(package)
                            if index < packages.count - 1 {
                                Rectangle()
                                    .fill(Theme.line)
                                    .frame(height: 1)
                                    .padding(.horizontal, Theme.pageInset)
                            }
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if loadFailed {
            Text(L("套餐暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            VStack(spacing: 16) {
                ForEach(0 ..< 4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(height: 112)
                        .padding(.horizontal, Theme.pageInset)
                }
            }
            .padding(.top, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// 整张卡片和「查看」都打开这一套的详情。返回再回到列表。
    private func packageCard(_ package: ExperiencePackage) -> some View {
        Button {
            openedPackageID = package.id
        } label: {
            HStack(alignment: .center, spacing: 14) {
                packageImage(package)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(package.number)
                            .font(Theme.songti(13))
                            .foregroundStyle(Theme.hint)
                        Text(L(package.seriesLabel))
                            .font(Theme.pingfang(12))
                            .foregroundStyle(Theme.hint)
                        if package.isFullyBooked {
                            Text(L("已约满"))
                                .font(Theme.pingfang(11))
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    Text(L(package.name))
                        .font(Theme.pingfang(17))
                        .foregroundStyle(Theme.title)
                        .padding(.top, 1)
                    Text(L(package.includedLine))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                        .padding(.top, 2)
                    Text(L(package.detailLine))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                    HStack(alignment: .firstTextBaseline) {
                        Text(Lf("%@ 起", String(describing: PriceFormat.yuan(package.startingPrice))))
                            .font(Theme.pingfang(15))
                            .foregroundStyle(Theme.title)
                        Spacer(minLength: 8)
                        Text(L("查看"))
                            .font(Theme.pingfang(14))
                            .foregroundStyle(Theme.accent)
                    }
                    .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(PackagePressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L(cardLabel(package)))
        .accessibilityHint(L("打开套餐详情"))
    }

    private func cardLabel(_ package: ExperiencePackage) -> String {
        var text = Lf("%@ %@ %@ %@ %@ %@ 起", String(describing: package.number), String(describing: package.seriesLabel), String(describing: package.name), String(describing: package.includedLine), String(describing: package.detailLine), String(describing: PriceFormat.yuan(package.startingPrice)))
        if package.isFullyBooked {
            text += L(" 已约满")
        }
        return text
    }

    @ViewBuilder
    private func packageImage(_ package: ExperiencePackage) -> some View {
        let side: CGFloat = 104
        let height: CGFloat = 132
        if UIImage(named: package.imageName) != nil {
            Image(package.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: height, alignment: .top)
                .clipped()
                .background(Theme.placeholder)
        } else {
            ZStack {
                Theme.placeholder
                Text(L(package.name))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
            .frame(width: side, height: height)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(PackageListTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onBack()
                        case .packages:
                            break
                        case .tryOn:
                            showTryOn = true
                        case .orders:
                            LoginGate.enter(session: session, pending: $pendingLogin) {
                                showOrders = true
                            }
                        case .profile:
                            showProfile = true
                        }
                    } label: {
                        Text(L(tab.rawValue))
                            .font(Theme.pingfang(13))
                            .fontWeight(tab == .packages ? .semibold : .regular)
                            .foregroundStyle(tab == .packages ? Theme.title : Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == .packages ? .isSelected : [])
                    .accessibilityHint(L(tabHint(tab)))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func tabHint(_ tab: PackageListTab) -> String {
        switch tab {
        case .runway:
            return L("回到首页")
        case .packages:
            return L("当前页面")
        case .tryOn:
            return L("打开试妆")
        case .orders:
            return L("打开我的订单")
        case .profile:
            return L("打开我的")
        }
    }

    private func load() async {
        let requested = filter
        loadFailed = false
        do {
            let loaded = try await client.fetchExperiencePackages(category: requested.requestCategory)
            guard requested == filter else { return }
            packages = loaded
        } catch {
            guard requested == filter else { return }
            packages = nil
            loadFailed = true
        }
    }
}

/// 列表顶上的四个字。和套餐自己的分类不是同一个类型：选「全部」时不向接口传分类。
private enum PackageListFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case daily = "日常"
    case travel = "旅拍"
    case ceremony = "仪式"

    var id: String { rawValue }

    var requestCategory: PackageCategory? {
        switch self {
        case .all:
            return nil
        case .daily:
            return .daily
        case .travel:
            return .travel
        case .ceremony:
            return .ceremony
        }
    }
}

/// 只画在套餐列表底部。首页走秀不加这一排。
private enum PackageListTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

private struct PackagePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
    }
}

#Preview {
    PackageListView(client: SampleGuestDataAccess(), draft: ReservationDraft(), onBack: {})
}
