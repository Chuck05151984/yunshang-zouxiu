import SwiftUI
import UIKit

/// 套餐详情。从套餐列表点卡片或「查看」进来，左上角返回回到列表。
/// 顶栏、字体、颜色和底部五项跟套餐列表一样。当前仍是「套餐」。
/// 「用我的照片试穿这套」和底部「试妆」打开试妆，并选中这一套。返回回到详情。
/// 底部「订单」未登录时先打开登录页，登录后进入我的订单。底部「我的」不要求登录。
/// 「预约这套」打开预约下单，带上这一套和已选加项。返回回到详情。
/// 可选加项只改这一页的合计和预约里的套餐费用，不改右上角预约单的数字。
/// 右上角预约单打开预约单。
struct PackageDetailView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let packageID: String
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void

    @State private var detail: ExperiencePackageDetail?
    @State private var loadFailed = false
    @State private var selectedAddOnIDs: Set<String> = []
    @State private var showTryOn = false
    @State private var showOrders = false
    @State private var showProfile = false
    @State private var showBooking = false
    @State private var bookingSubject: BookingSubject?
    @State private var showReservationCart = false
    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?

    init(
        packageID: String,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void = {}
    ) {
        self.packageID = packageID
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            Group {
                if let detail {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            hero(detail.package)
                            info(detail)
                        }
                        .padding(.bottom, 18)
                    }
                    .scrollIndicators(.hidden)
                } else if loadFailed {
                    Text(L("这套套餐暂时没有打开"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 24)
                } else {
                    heroPlaceholder
                        .padding(.horizontal, Theme.pageInset)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .overlay {
            if showTryOn {
                TryOnView(
                    presetPackageID: packageID,
                    client: client,
                    draft: draft,
                    onBack: { showTryOn = false },
                    onGoHome: onGoHome,
                    onOpenPackages: {
                        showTryOn = false
                        onOpenPackages()
                    },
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
                    onGoHome()
                }, onOpenPackages: {
                    onBack()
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
                    onGoHome()
                }, onOpenPackages: {
                    onBack()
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
        .task(id: packageID) {
            selectedAddOnIDs = []
            await load()
        }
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

    private var heroPlaceholder: some View {
        Theme.placeholder
            .frame(maxWidth: .infinity)
            .frame(height: 210)
    }

    /// 横图区域固定高度，避免全身图把详情撑得比屏幕还长。裁切靠上，露出脸和上身。
    private func hero(_ package: ExperiencePackage) -> some View {
        GeometryReader { geo in
            ZStack {
                Theme.placeholder
                if let image = UIImage(named: package.imageName) {
                    croppedLook(named: package.imageName, image: image, size: geo.size)
                } else {
                    Text(L(package.name))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.hint)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .frame(height: 210)
        .padding(.horizontal, Theme.pageInset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L(package.name))
    }

    /// 按图片自己的比例铺满宽度，再从上方裁到横图高度。
    private func croppedLook(named name: String, image: UIImage, size: CGSize) -> some View {
        let naturalHeight = size.width * image.size.height / max(image.size.width, 1)
        return Image(name)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: max(naturalHeight, size.height), alignment: .top)
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipped()
    }

    private func info(_ detail: ExperiencePackageDetail) -> some View {
        let package = detail.package
        return VStack(alignment: .leading, spacing: 0) {
            Text(Lf("%@ %@ · 套餐详情", String(describing: package.number), String(describing: package.seriesLabel)))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
                .padding(.top, 16)

            Text(L(package.name))
                .font(Theme.songti(28))
                .foregroundStyle(Theme.title)
                .padding(.top, 10)

            Text(L(package.summary))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)

            Text("\(package.duration) · \(package.scene)")
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)

            Text(L("包含项目"))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.title)
                .padding(.top, 22)

            FlowRow(spacing: 8, lineSpacing: 8) {
                ForEach(package.includedNames, id: \.self) { name in
                    includedPill(name)
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L(package.includedNames.joined(separator: "、")))

            Text(L("可选加项"))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.title)
                .padding(.top, 22)

            VStack(spacing: 0) {
                ForEach(detail.addOns) { addOn in
                    addOnRow(addOn)
                }
            }
            .padding(.top, 4)

            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.top, 6)

            HStack(alignment: .firstTextBaseline) {
                Text(L("合计"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Spacer(minLength: 12)
                Text(PriceFormat.yuan(total(package: package, addOns: detail.addOns)))
                    .font(Theme.pingfang(20))
                    .foregroundStyle(Theme.title)
            }
            .padding(.top, 14)
            .accessibilityElement(children: .combine)

            actionButtons
                .padding(.top, 16)
        }
        .padding(.horizontal, Theme.pageInset)
    }

    /// 套餐自带的项目。只摆出来，没有取消。
    private func includedPill(_ name: String) -> some View {
        Text(L(name))
            .font(Theme.pingfang(14))
            .foregroundStyle(Theme.title)
            .padding(.horizontal, 16)
            .frame(height: 32)
            .overlay {
                Capsule().stroke(Theme.secondary.opacity(0.28), lineWidth: 1)
            }
    }

    private func addOnRow(_ addOn: PackageAddOn) -> some View {
        let selected = selectedAddOnIDs.contains(addOn.id)
        return Button {
            if selected {
                selectedAddOnIDs.remove(addOn.id)
            } else {
                selectedAddOnIDs.insert(addOn.id)
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(addOn.name))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.title)
                    Text(PriceFormat.yuan(addOn.price))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 8)
                Text(L(selected ? "已加入" : L("+ 加入")))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(selected ? Color.white : Theme.title)
                    .frame(width: 86, height: 32)
                    .background(Capsule().fill(selected ? Theme.buttonBlack : Theme.background))
                    .overlay {
                        if !selected {
                            Capsule().stroke(Theme.secondary.opacity(0.28), lineWidth: 1)
                        }
                    }
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            selected
                ? Lf("取消%@，%@", String(describing: addOn.name), String(describing: PriceFormat.yuan(addOn.price)))
                : Lf("加入%@，%@", String(describing: addOn.name), String(describing: PriceFormat.yuan(addOn.price)))
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func total(package: ExperiencePackage, addOns: [PackageAddOn]) -> Int {
        let extra = addOns.reduce(0) { sum, addOn in
            selectedAddOnIDs.contains(addOn.id) ? sum + addOn.price : sum
        }
        return package.startingPrice + extra
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                showTryOn = true
            } label: {
                Text(L("用我的照片试穿这套"))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.background)
                    .clipShape(Capsule())
                    .overlay {
                        Capsule().stroke(Theme.buttonBlack, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("打开试妆，并选中这套"))

            Button {
                guard let detail else { return }
                bookingSubject = .package(detail.package, addOns: selectedAddOns(in: detail))
                showBooking = true
            } label: {
                Text(L("预约这套"))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .frame(width: 118, height: 44)
                    .background(Theme.buttonBlack)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("打开预约下单"))
        }
    }

    private func selectedAddOns(in detail: ExperiencePackageDetail) -> [PackageAddOn] {
        detail.addOns.filter { selectedAddOnIDs.contains($0.id) }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(PackageDetailTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onGoHome()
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

    private func tabHint(_ tab: PackageDetailTab) -> String {
        switch tab {
        case .runway:
            return L("回到首页")
        case .packages:
            return L("当前页面")
        case .tryOn:
            return L("打开试妆，并选中这套")
        case .orders:
            return L("打开我的订单")
        case .profile:
            return L("打开我的")
        }
    }

    private func load() async {
        let requested = packageID
        loadFailed = false
        do {
            let loaded = try await client.fetchExperiencePackage(id: requested)
            guard requested == packageID else { return }
            detail = loaded
        } catch {
            guard requested == packageID else { return }
            detail = nil
            loadFailed = true
        }
    }
}

/// 只画在套餐详情底部，五项和套餐列表一样。
private enum PackageDetailTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

/// 包含项目太长时换行，不把胶囊挤出屏幕。
private struct FlowRow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(CGFloat(0)) { $0 + $1.height } + lineSpacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        var index = 0
        for row in rows {
            var x = bounds.minX
            for size in row.sizes {
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: size.width, height: size.height)
                )
                x += size.width + spacing
                index += 1
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var result: [Row] = []
        var current = Row()
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            let nextWidth = current.sizes.isEmpty ? size.width : current.width + spacing + size.width
            if !current.sizes.isEmpty, nextWidth > maxWidth {
                result.append(current)
                current = Row()
            }
            if current.sizes.isEmpty {
                current.width = size.width
            } else {
                current.width += spacing + size.width
            }
            current.sizes.append(size)
            current.height = max(current.height, size.height)
        }
        if !current.sizes.isEmpty {
            result.append(current)
        }
        return result
    }
}

#Preview {
    PackageDetailView(
        packageID: "package-gathering",
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {}
    )
}
