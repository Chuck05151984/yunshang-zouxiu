import SwiftUI

/// 会员中心。从「我的」资料下方的「会员中心」进入。左上角返回回到「我的」。
/// 浏览这一版不要求登录。右上角预约单打开预约单。
/// 「开通」和「续费会员」按设计图显示。文档没写第一版怎么开通或续费，点了不跳转，不接支付，也不改会员状态。
/// 方案价格和等级名称文档没给，页面上不写。
/// 底部五项里「我的」是当前项。
struct MemberCenterView: View {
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
            Text("会员信息暂时没有加载出来")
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
                        Text("云")
                            .font(Theme.songti(16))
                            .foregroundStyle(Color.white)
                    }
                Text("云裳")
                    .font(Theme.songti(15))
                    .tracking(3)
                    .foregroundStyle(Theme.title)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("云裳")

            HStack(spacing: 0) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.title)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回")

                Spacer()

                Button {
                    showReservationCart = true
                } label: {
                    HStack(spacing: 6) {
                        Text("预约单")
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
                .accessibilityLabel("预约单 \(draft.count)")
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("会员")
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text("会员中心")
                .font(Theme.songti(26))
                .tracking(2)
                .foregroundStyle(Theme.title)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            Text("有效期内可以多次换装、换妆造。")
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
                Text(info.nickname)
                    .font(Theme.songti(20))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(currentPlanLabel(info.currentPlanName))
                    .font(Theme.pingfang(12))
                    .tracking(1)
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            HStack(alignment: .top, spacing: 12) {
                stat(label: "有效期", value: info.validityLabel, unit: nil)
                stat(
                    label: "剩余换装次数",
                    value: "\(info.remainingOutfitChanges)",
                    unit: "次"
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
        "当前方案\u{3000}\(name)"
    }

    private func stat(label: String, value: String, unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Theme.pingfang(11))
                .tracking(1)
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(Theme.songti(16))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let unit {
                    Text(unit)
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenStat(label: label, value: value, unit: unit))
    }

    private func spokenStat(label: String, value: String, unit: String?) -> String {
        if let unit {
            return "\(label) \(value) \(unit)"
        }
        return "\(label) \(value)"
    }

    private func benefitBlock(_ info: MembershipCenter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel("权益")
            ForEach(info.benefits) { benefit in
                HStack(spacing: 8) {
                    Text(benefit.title)
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Theme.body)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(benefit.availability)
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
            sectionLabel("会员方案")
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
                Text(plan.name)
                    .font(Theme.songti(18))
                    .tracking(1)
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Text(plan.summary)
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if plan.isCurrent {
                Text("当前方案")
                    .font(Theme.pingfang(12))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
            } else {
                Button {
                    // 开通第一版怎么处理，文档没写。不跳转，不接支付，也不改当前方案。
                } label: {
                    Text("开通")
                        .font(Theme.pingfang(12))
                        .tracking(1)
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .frame(minWidth: 44, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("开通\(plan.name)")
                .accessibilityHint("这一版不接支付")
            }
        }
        .padding(.vertical, 13)
    }

    private var note: some View {
        Text("以上为示例会员信息。方案价格尚未确定，第一版不接真实支付。")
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
            // 续费第一版怎么处理，文档没写。不跳转，不接支付，也不改会员状态。
        } label: {
            Text("续费会员")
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
        .accessibilityHint("这一版不接支付")
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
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
                        Text(tab.rawValue)
                            .font(Theme.pingfang(13))
                            .fontWeight(tab == .profile ? .semibold : .regular)
                            .foregroundStyle(tab == .profile ? Theme.title : Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == .profile ? .isSelected : [])
                    .accessibilityHint(tabHint(tab))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func tabHint(_ tab: MemberTab) -> String {
        switch tab {
        case .runway:
            return "回到首页"
        case .packages:
            return "打开套餐列表"
        case .tryOn:
            return "打开试妆"
        case .orders:
            return "打开我的订单"
        case .profile:
            return "当前页面"
        }
    }

    private func load() async {
        loadFailed = false
        do {
            membership = try await client.fetchMembershipCenter()
        } catch {
            membership = nil
            loadFailed = true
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
