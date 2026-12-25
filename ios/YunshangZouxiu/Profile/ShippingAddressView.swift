import SwiftUI

/// 收货地址。从「我的」里的「收货地址」进入。左上角返回回到「我的」。
/// 列表按已确认的设计图显示两条示例。不接服务端，不接地图，也不做删除。
/// 设计图没有编辑页和新增页。点「编辑」或「新增地址」留在这一页，不跳到别的页。
/// 右上角预约单打开预约单，数字是当前已加入的项数。刚打开是 0。
/// 这一页不另加登录。底部五项当前是「我的」。
struct ShippingAddressView: View {
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void

    @State private var addresses: [ShippingAddress]?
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
        if let addresses {
            VStack(spacing: 0) {
                header(count: addresses.count)
                ScrollView {
                    addressList(addresses)
                        .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                addButton
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loadFailed {
            Text("收货地址暂时没有加载出来")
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

    private func header(count: Int) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("个人信息")
                    .font(Theme.pingfang(11))
                    .tracking(2)
                    .foregroundStyle(Theme.hint)
                Text("收货地址")
                    .font(Theme.songti(26))
                    .tracking(2)
                    .foregroundStyle(Theme.title)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            Text("共 \(count) 个地址")
                .font(Theme.pingfang(11))
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
                .padding(.bottom, 5)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 6)
    }

    private func addressList(_ addresses: [ShippingAddress]) -> some View {
        VStack(spacing: 0) {
            if addresses.isEmpty {
                Text("暂时没有收货地址")
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.top, 24)
            }
            ForEach(addresses) { address in
                addressRow(address)
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                    .padding(.horizontal, Theme.pageInset)
            }
        }
        .padding(.top, addresses.isEmpty ? 0 : 10)
    }

    private func addressRow(_ address: ShippingAddress) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 8) {
                    Text(address.contactName)
                        .font(Theme.songti(18))
                        .foregroundStyle(Theme.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if address.isDefault {
                        defaultTag
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(address.isDefault ? "\(address.contactName)，默认" : address.contactName)

                Spacer(minLength: 12)

                Button(action: stayHere) {
                    Text("编辑")
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.hint)
                        .lineLimit(1)
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑\(address.addressLine)")
                .accessibilityHint("这一版不打开编辑页")
            }

            Text(address.addressLine)
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.body)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            Text(address.delivery.rawValue)
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
                .padding(.top, 4)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }

    /// 朱红描边小标签。只有默认地址显示。
    private var defaultTag: some View {
        Text("默认")
            .font(Theme.pingfang(10))
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .stroke(Theme.accent, lineWidth: 1)
            }
            .fixedSize()
    }

    /// 设计图没有下一页。点了留在收货地址，不新做页面，也不跳到别的页。
    private func stayHere() {}

    private var addButton: some View {
        Button(action: stayHere) {
            Text("新增地址")
                .font(Theme.pingfang(16))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
        .accessibilityHint("这一版不打开新增页")
    }

    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 16) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(width: 120, height: 28)
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(height: 64)
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.placeholder)
                .frame(height: 64)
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
                ForEach(ShippingAddressTab.allCases) { tab in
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

    private func tabHint(_ tab: ShippingAddressTab) -> String {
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
            addresses = try await client.fetchShippingAddresses()
        } catch {
            addresses = nil
            loadFailed = true
        }
    }
}

private enum ShippingAddressTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

#Preview {
    ShippingAddressView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenOrders: {}
    )
}
