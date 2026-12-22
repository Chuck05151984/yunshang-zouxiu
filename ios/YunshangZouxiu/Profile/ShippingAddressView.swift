import SwiftUI

/// 收货地址。从「我的」里的「收货地址」进入。左上角返回回到「我的」。
/// 刚打开按已确认的设计图显示两条示例。点「编辑」打开编辑地址，带上这一条。
/// 点「新增地址」打开新增地址，内容为空。改动只在这次打开应用里留着。
/// 不接服务端，不接地图。列表上没有删除，删除在编辑页。
/// 右上角预约单打开预约单，数字是当前已加入的项数。刚打开是 0。
/// 这一页不另加登录。底部五项当前是「我的」。
struct ShippingAddressView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void

    @Environment(\.sessionShippingAddresses) private var sessionShippingAddresses

    @State private var addresses: [ShippingAddress]?
    @State private var loadFailed = false
    @State private var showTryOn = false
    @State private var showReservationCart = false
    @State private var editor: AddressEditor?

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
            if let editor {
                addressForm(editor)
                    .id(editor.id)
                    .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: editor)
        .task {
            await load()
        }
    }

    private func addressForm(_ editor: AddressEditor) -> AddressFormView {
        let current = shownAddresses ?? []
        switch editor {
        case .edit(let address):
            return AddressFormView(
                mode: .edit(address),
                otherAddressCount: current.filter { $0.id != address.id }.count,
                client: client,
                draft: draft,
                onBack: { self.editor = nil },
                onSave: { contact, line, delivery, isDefault in
                    save(editingID: address.id, contact: contact, line: line, delivery: delivery, isDefault: isDefault)
                },
                onDelete: { remove(id: address.id) },
                onGoHome: onGoHome,
                onOpenPackages: onOpenPackages,
                onOpenOrders: onOpenOrders,
                onOpenProfile: onBack
            )
        case .add:
            return AddressFormView(
                mode: .add,
                otherAddressCount: current.count,
                client: client,
                draft: draft,
                onBack: { self.editor = nil },
                onSave: { contact, line, delivery, isDefault in
                    save(editingID: nil, contact: contact, line: line, delivery: delivery, isDefault: isDefault)
                },
                onGoHome: onGoHome,
                onOpenPackages: onOpenPackages,
                onOpenOrders: onOpenOrders,
                onOpenProfile: onBack
            )
        }
    }

    private func currentAddresses() -> [ShippingAddress] {
        sessionShippingAddresses.addresses ?? addresses ?? []
    }

    private func save(
        editingID: String?,
        contact: String,
        line: String,
        delivery: DeliveryMethod,
        isDefault: Bool
    ) {
        guard ShippingAddressEdits.emptyNotice(contact: contact, address: line) == nil else { return }
        sessionShippingAddresses.addresses = ShippingAddressEdits.saved(
            list: currentAddresses(),
            editingID: editingID,
            contactName: contact,
            addressLine: line,
            delivery: delivery,
            isDefault: isDefault
        )
        editor = nil
    }

    private func remove(id: String) {
        sessionShippingAddresses.addresses = ShippingAddressEdits.deleted(
            list: currentAddresses(),
            id: id
        )
        editor = nil
    }

    /// 这次改过就用改过的。没改过用刚加载的示例。空数组是都删光了，不再退回示例。
    private var shownAddresses: [ShippingAddress]? {
        if let edited = sessionShippingAddresses.addresses {
            return edited
        }
        return addresses
    }

    @ViewBuilder
    private var middle: some View {
        if let addresses = shownAddresses {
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
            Text(L("收货地址暂时没有加载出来"))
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

    private func header(count: Int) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("个人信息"))
                    .font(Theme.pingfang(11))
                    .tracking(2)
                    .foregroundStyle(Theme.hint)
                Text(L("收货地址"))
                    .font(Theme.songti(26))
                    .tracking(2)
                    .foregroundStyle(Theme.title)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            Text(Lf("共 %@ 个地址", String(describing: count)))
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
                Text(L("暂时没有收货地址"))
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
                    Text(L(address.contactName))
                        .font(Theme.songti(18))
                        .foregroundStyle(Theme.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if address.isDefault {
                        defaultTag
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(address.isDefault ? Lf("%@，默认", String(describing: address.contactName)) : address.contactName)

                Spacer(minLength: 12)

                Button {
                    editor = .edit(address)
                } label: {
                    Text(L("编辑"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.hint)
                        .lineLimit(1)
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Lf("编辑%@", String(describing: address.addressLine)))
                .accessibilityHint(L("打开编辑地址"))
            }

            Text(L(address.addressLine))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.body)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            Text(L(address.delivery.rawValue))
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
        Text(L("默认"))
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

    private var addButton: some View {
        Button {
            editor = .add
        } label: {
            Text(L("新增地址"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
        .accessibilityHint(L("打开新增地址"))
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

    private func tabHint(_ tab: ShippingAddressTab) -> String {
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
        if sessionShippingAddresses.addresses != nil {
            return
        }
        loadFailed = false
        do {
            addresses = try await client.fetchShippingAddresses()
        } catch {
            addresses = nil
            loadFailed = true
        }
    }
}

private enum AddressEditor: Equatable, Identifiable {
    case edit(ShippingAddress)
    case add

    var id: String {
        switch self {
        case .edit(let address):
            return "edit-\(address.id)"
        case .add:
            return "add"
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
