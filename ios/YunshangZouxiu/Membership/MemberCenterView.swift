import SwiftUI

/// 会员中心。从「我的」资料下方的「会员中心」进入。左上角返回回到「我的」。
/// 浏览这一版不要求登录。右上角预约单打开预约单。
/// 季卡的「开通」和底部「续费会员」从底部弹出确认。确认后只改这次打开应用里的方案和有效期。
/// 不接支付，不写价格，也不写等级名称。关掉应用回到示例月卡。
/// 「我的」仍显示示例方案，不跟着改。
/// 底部五项里「我的」是当前项。
struct MemberCenterView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void

    @State private var membership: MembershipCenter?
    @State private var loadFailed = false
    @State private var showTryOn = false
    @State private var showReservationCart = false
    /// 开通或续费的确认面板。取消或点外面就清掉，不改方案。
    @State private var pendingChange: MembershipChange?

    init(
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void
    ) {
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenOrders = onOpenOrders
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
                    onOpenOrders: {
                        showTryOn = false
                        onOpenOrders()
                    },
                    onOpenProfile: {
                        showTryOn = false
                        onBack()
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
                onOpenOrders()
            },
            onOpenProfile: {
                showReservationCart = false
                onBack()
            }
        )
        .overlay {
            ZStack(alignment: .bottom) {
                if let pendingChange,
                   let membership,
                   let copy = confirmCopy(for: pendingChange, current: membership) {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { self.pendingChange = nil }
                        .transition(.opacity)
                        .accessibilityHidden(true)
                    MembershipConfirmCover(
                        copy: copy,
                        onConfirm: { apply(pendingChange, to: membership) },
                        onCancel: { self.pendingChange = nil }
                    )
                    .transition(.move(edge: .bottom))
                }
            }
            .allowsHitTesting(pendingChange != nil)
            .animation(.easeInOut(duration: 0.28), value: pendingChange)
        }
        .task {
            await load()
        }
    }

    @ViewBuilder
    private var middle: some View {
        if let membership {
            VStack(spacing: 0) {
                details(membership)
                renewButton
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loadFailed {
            Text(L("会员信息暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            placeholder
        }
    }

    private func details(_ info: MembershipCenter) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                currentBlock(info)
                benefitBlock(info)
                planBlock(info)
                note
            }
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            Text(L("会员"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L("会员中心"))
                .font(Theme.songti(26))
                .tracking(2)
                .foregroundStyle(Theme.title)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            Text(L("有效期内可以多次换装、换妆造。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func currentBlock(_ info: MembershipCenter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L(info.nickname))
                    .font(Theme.songti(20))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(L(currentPlanLabel(info.currentPlanName)))
                    .font(Theme.pingfang(12))
                    .tracking(1)
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            HStack(alignment: .top, spacing: 12) {
                stat(label: L("有效期"), value: info.validityLabel, unit: nil)
                stat(
                    label: L("剩余换装次数"),
                    value: "\(info.remainingOutfitChanges)",
                    unit: L("次")
                )
            }
            .padding(.top, 14)
        }
        .padding(.top, 16)
        .padding(.bottom, 14)
        .overlay(alignment: .top) {
            hairline
        }
        .overlay(alignment: .bottom) {
            hairline
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 16)
    }

    /// 设计图在「当前方案」和方案名之间是一个全角空格。
    private func currentPlanLabel(_ name: String) -> String {
        Lf("当前方案\u{3000}%@", String(describing: L(name)))
    }

    private func stat(label: String, value: String, unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L(label))
                .font(Theme.pingfang(11))
                .tracking(1)
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(L(value))
                    .font(Theme.songti(16))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let unit {
                    Text(L(unit))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L(spokenStat(label: label, value: value, unit: unit)))
    }

    private func spokenStat(label: String, value: String, unit: String?) -> String {
        if let unit {
            return "\(label) \(value) \(unit)"
        }
        return "\(label) \(value)"
    }

    private func benefitBlock(_ info: MembershipCenter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel(L("权益"))
            ForEach(info.benefits) { benefit in
                HStack(spacing: 8) {
                    Text(L(benefit.title))
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Theme.body)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(L(benefit.availability))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.hint)
                        .lineLimit(1)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                hairline
            }
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func planBlock(_ info: MembershipCenter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel(L("会员方案"))
            ForEach(info.plans) { plan in
                planRow(plan)
                hairline
            }
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func planRow(_ plan: MembershipPlan) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L(plan.name))
                    .font(Theme.songti(18))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Text(L(plan.summary))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if plan.isCurrent {
                Text(L("当前方案"))
                    .font(Theme.pingfang(12))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
            } else {
                Button {
                    openActivate(plan.name)
                } label: {
                    Text(L("开通"))
                        .font(Theme.pingfang(12))
                        .tracking(1)
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .frame(minWidth: 44, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Lf("开通%@", String(describing: plan.name)))
                .accessibilityHint(L("打开确认，确认后不会扣款"))
            }
        }
        .padding(.vertical, 13)
    }

    private var note: some View {
        Text(L("当前开通和续费不会扣款。"))
            .font(Theme.pingfang(11))
            .tracking(0.5)
            .foregroundStyle(Theme.whisper)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            .padding(.horizontal, Theme.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var renewButton: some View {
        Button {
            openRenew()
        } label: {
            Text(L("续费会员"))
                .font(Theme.pingfang(15))
                .tracking(2)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .accessibilityHint(L("打开续费确认，确认后不会扣款"))
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(L(text))
            .font(Theme.pingfang(11))
            .tracking(2)
            .foregroundStyle(Theme.hint)
            .padding(.top, 16)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }

    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 16) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(width: 120, height: 28)
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(height: 72)
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(height: 18)
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(height: 18)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(MemberTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onGoHome()
                        case .packages:
                            onOpenPackages()
                        case .tryOn:
                            showTryOn = true
                        case .orders:
                            onOpenOrders()
                        case .profile:
                            break
                        }
                    } label: {
                        Text(L(tab.rawValue))
                            .font(Theme.pingfang(13))
                            .fontWeight(tab == .profile ? .semibold : .regular)
                            .foregroundStyle(tab == .profile ? Theme.title : Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == .profile ? .isSelected : [])
                    .accessibilityHint(L(tabHint(tab)))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func tabHint(_ tab: MemberTab) -> String {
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
            return L("当前页面")
        }
    }

    private func load() async {
        loadFailed = false
        do {
            let sample = try await client.fetchMembershipCenter()
            membership = SessionMembership.shared.applied(to: sample)
        } catch {
            membership = nil
            loadFailed = true
        }
    }

    private func openActivate(_ planName: String) {
        guard let membership,
              MembershipConfirmCopy.activate(current: membership, planName: planName) != nil else {
            return
        }
        pendingChange = .activate(planName)
    }

    private func openRenew() {
        guard let membership,
              MembershipConfirmCopy.renew(current: membership) != nil else {
            return
        }
        pendingChange = .renew
    }

    private func confirmCopy(for change: MembershipChange, current: MembershipCenter) -> MembershipConfirmCopy? {
        switch change {
        case .activate(let planName):
            return MembershipConfirmCopy.activate(current: current, planName: planName)
        case .renew:
            return MembershipConfirmCopy.renew(current: current)
        }
    }

    /// 确认后先改这次打开应用里的会员，再关掉面板。算不出来就只关掉，不改页面。
    private func apply(_ change: MembershipChange, to current: MembershipCenter) {
        defer { pendingChange = nil }
        switch change {
        case .activate(let planName):
            guard let label = MembershipTerm.openedValidity(planName: planName) else { return }
            membership = SessionMembership.shared.remember(
                planName: planName,
                validityLabel: label,
                on: current
            )
        case .renew:
            guard let label = MembershipTerm.renewedValidity(
                planName: current.currentPlanName,
                validityLabel: current.validityLabel
            ) else { return }
            membership = SessionMembership.shared.remember(
                planName: current.currentPlanName,
                validityLabel: label,
                on: current
            )
        }
    }
}

private enum MemberTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

/// 从底部弹出的那一块确认。开通和续费用同一块面板，文案不同。
private enum MembershipChange: Equatable {
    case activate(String)
    case renew
}

private struct MembershipConfirmRow: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

private struct MembershipConfirmCopy {
    let kicker: String
    let title: String
    let rows: [MembershipConfirmRow]
    let confirmTitle: String

    static let footnotes = [
        L("第一版不接真实支付，确认后不会产生扣款。"),
        L("改动只在这次打开应用期间保留。")
    ]

    static func activate(current: MembershipCenter, planName: String) -> MembershipConfirmCopy? {
        guard let validity = MembershipTerm.openedValidity(planName: planName) else { return nil }
        return MembershipConfirmCopy(
            kicker: L("会员方案"),
            title: Lf("确认开通%@", String(describing: planName)),
            rows: [
                MembershipConfirmRow(label: L("当前方案"), value: "\(current.currentPlanName) \u{2192} \(planName)"),
                MembershipConfirmRow(label: L("开通后有效期"), value: validity)
            ],
            confirmTitle: L("确认开通")
        )
    }

    static func renew(current: MembershipCenter) -> MembershipConfirmCopy? {
        guard let next = MembershipTerm.renewedValidity(
            planName: current.currentPlanName,
            validityLabel: current.validityLabel
        ) else { return nil }
        return MembershipConfirmCopy(
            kicker: L("会员"),
            title: L("确认续费会员"),
            rows: [
                MembershipConfirmRow(label: L("当前方案"), value: current.currentPlanName),
                MembershipConfirmRow(label: L("有效期"), value: current.validityLabel),
                MembershipConfirmRow(label: L("续费后有效期"), value: next)
            ],
            confirmTitle: L("确认续费")
        )
    }
}

/// 底部白色确认面板。点「取消」、点变暗的地方，或把顶部灰条向下拖，都只关掉，不改会员。
private struct MembershipConfirmCover: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let copy: MembershipConfirmCopy
    var onConfirm: () -> Void
    var onCancel: () -> Void

    var body: some View {
        let _ = languageRuntime.revision
        sheet
            .accessibilityAddTraits(.isModal)
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            handle
            Text(L(copy.kicker))
                .font(Theme.pingfang(12))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L(copy.title))
                .font(Theme.songti(26))
                .foregroundStyle(Theme.title)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(copy.rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(L(row.label))
                            .font(Theme.pingfang(15))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(L(row.value))
                            .font(Theme.pingfang(15))
                            .foregroundStyle(Theme.title)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(.vertical, 14)
                    .accessibilityElement(children: .combine)

                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(MembershipConfirmCopy.footnotes, id: \.self) { line in
                    Text(L(line))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .combine)

            Button(action: onConfirm) {
                Text(L(copy.confirmTitle))
                    .font(Theme.pingfang(15))
                    .tracking(2)
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            .padding(.top, 20)
            .accessibilityHint(L("不会产生扣款"))

            Button(action: onCancel) {
                Text(L("取消"))
                    .font(Theme.pingfang(15))
                    .tracking(2)
                    .foregroundStyle(Theme.title)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.background))
                    .overlay {
                        Capsule().stroke(Theme.hint, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.background)
                .ignoresSafeArea(edges: .bottom)
                .onTapGesture {}
        }
    }

    /// 设计图顶部的灰色横条。向下拖一下，和点「取消」一样。
    private var handle: some View {
        Capsule()
            .fill(Theme.hint.opacity(0.45))
            .frame(width: 36, height: 5)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 14)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onEnded { value in
                        if value.translation.height > 48 {
                            onCancel()
                        }
                    }
            )
            .accessibilityHidden(true)
    }
}

#Preview {
    MemberCenterView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenOrders: {}
    )
}
