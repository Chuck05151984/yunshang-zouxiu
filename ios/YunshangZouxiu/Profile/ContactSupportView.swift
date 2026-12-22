import SwiftUI

/// 联系客服。从「我的」里「帮助」下面的「联系客服」进入。左上角返回回到「我的」。
/// 按已确认的设计图显示示例客服和四条常见问题。问题和答案直接写在这一页上。
/// 服务时间是「示例」，不改成「我的」那一行右边的「工作日 9:00–18:00」。
/// 不接真实客服，不聊天，不拨号，不支付，也不接服务端。这一页不另加登录。
/// 右上角预约单打开预约单，数字是当前已加入的项数。刚打开是 0。
/// 底部五项当前是「我的」。
struct ContactSupportView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void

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
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    serviceCard
                        .padding(.top, 18)
                    questions
                        .padding(.top, 22)
                }
                .padding(.bottom, 24)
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
        VStack(alignment: .leading, spacing: 2) {
            Text(L("帮助"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L("联系客服"))
                .font(Theme.songti(26))
                .tracking(2)
                .foregroundStyle(Theme.title)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 浅灰卡片只展示示例。直角，没有描边。不能点，不打开聊天，也不拨号。
    private var serviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("客服"))
                .font(Theme.pingfang(17))
                .foregroundStyle(Theme.title)
            Text(L("服务时间：工作日 9:00–18:00"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 20)
        .background(Theme.placeholder)
        .padding(.horizontal, Theme.pageInset)
        .accessibilityElement(children: .combine)
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("常见问题"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)

            ForEach(Self.answers) { item in
                hairline
                answerRow(item)
            }
            hairline
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func answerRow(_ item: SupportAnswer) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L(item.question))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.body)
                .fixedSize(horizontal: false, vertical: true)
            Text(L(item.answer))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
        .accessibilityElement(children: .combine)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(ContactSupportTab.allCases) { tab in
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

    private func tabHint(_ tab: ContactSupportTab) -> String {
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

    /// 设计图上的四条。问题和答案都直接显示，不做成要点开才看见。
    private static let answers: [SupportAnswer] = [
        SupportAnswer(
            question: L("押金和套餐费用是一起收吗？"),
            answer: L("不是。押金与套餐费用分开收取。")
        ),
        SupportAnswer(
            question: L("衣服有轻微污渍或小损坏怎么办？"),
            answer: L("轻微污渍或小损坏扣 50 元，从押金中扣除。")
        ),
        SupportAnswer(
            question: L("逾期归还会怎么扣？"),
            answer: L("逾期每天扣 50 元，最多扣到押金。")
        ),
        SupportAnswer(
            question: L("有哪些配送方式？"),
            answer: L("可以选择送到酒店、送到家里或到店自取。")
        )
    ]
}

private struct SupportAnswer: Identifiable {
    let question: String
    let answer: String

    var id: String { question }
}

private enum ContactSupportTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

#Preview {
    ContactSupportView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenOrders: {}
    )
}
