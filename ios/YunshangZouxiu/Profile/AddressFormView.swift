import SwiftUI

/// 编辑地址或新增地址。从收货地址列表的「编辑」或「新增地址」进入。
/// 左上角返回回到列表，不保存。字段只有列表上已经有的：联系人、地址、配送方式、是否默认。
/// 配送方式只给「送到家里」和「送到酒店」。没有手机号、省市区和地图。
/// 联系人或地址空着时不保存。编辑可以删除，新增没有删除，也不做确认弹窗。
/// 右上角预约单打开预约单，数字是当前已加入的项数。刚打开是 0。
/// 这一页不另加登录，不接服务端。底部五项当前是「我的」。
struct AddressFormView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    enum Mode: Equatable {
        case edit(ShippingAddress)
        case add
    }

    private let mode: Mode
    /// 除了正在编辑的这一条，列表里还有几条。新增时就是现有条数。
    /// 为 0 时这一条必须是默认，开关不能关掉。
    private let otherAddressCount: Int
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onSave: (String, String, DeliveryMethod, Bool) -> Void
    var onDelete: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @State private var contactName: String
    @State private var addressLine: String
    @State private var delivery: DeliveryMethod
    @State private var isDefault: Bool
    @State private var notice: String?
    @State private var showTryOn = false
    @State private var showReservationCart = false
    @FocusState private var focusedField: Field?

    init(
        mode: Mode,
        otherAddressCount: Int,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onSave: @escaping (String, String, DeliveryMethod, Bool) -> Void,
        onDelete: @escaping () -> Void = {},
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.mode = mode
        self.otherAddressCount = otherAddressCount
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onSave = onSave
        self.onDelete = onDelete
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenOrders = onOpenOrders
        self.onOpenProfile = onOpenProfile
        switch mode {
        case .edit(let address):
            _contactName = State(initialValue: address.contactName)
            _addressLine = State(initialValue: address.addressLine)
            _delivery = State(initialValue: ShippingAddressEdits.listed(address.delivery))
            _isDefault = State(initialValue: address.isDefault || otherAddressCount == 0)
        case .add:
            _contactName = State(initialValue: "")
            _addressLine = State(initialValue: "")
            _delivery = State(initialValue: .home)
            _isDefault = State(initialValue: otherAddressCount == 0)
        }
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    contactRow
                    hairline
                    addressRow
                    hairline
                    deliveryBlock
                    hairline
                    defaultRow
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            if let notice {
                Text(L(notice))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.bottom, 8)
                    .accessibilityAddTraits(.updatesFrequently)
            }

            if showsDelete {
                deleteButton
            }

            saveButton
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 12)
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .onChange(of: contactName) { _, _ in
            clearNoticeIfFilled()
        }
        .onChange(of: addressLine) { _, _ in
            clearNoticeIfFilled()
        }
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
                        onOpenProfile()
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
                onOpenProfile()
            }
        )
    }

    private var showsDelete: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var pageTitle: String {
        switch mode {
        case .edit:
            return L("编辑地址")
        case .add:
            return L("新增地址")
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
                .accessibilityHint(L("不保存，回到收货地址"))

                Spacer()

                Button {
                    focusedField = nil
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
            Text(L("个人信息"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L(pageTitle))
                .font(Theme.songti(26))
                .tracking(2)
                .foregroundStyle(Theme.title)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var contactRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(L("联系人"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .layoutPriority(1)
            TextField(
                "",
                text: $contactName,
                prompt: Text(L("请填写联系人"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.hint)
            )
            .font(Theme.pingfang(16))
            .foregroundStyle(Theme.title)
            .multilineTextAlignment(.trailing)
            .focused($focusedField, equals: .contact)
            .submitLabel(.next)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .textContentType(.name)
            .onSubmit { focusedField = .address }
            .accessibilityLabel(L("联系人"))
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 22)
        .padding(.bottom, 14)
    }

    private var addressRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(L("地址"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .layoutPriority(1)
            TextField(
                "",
                text: $addressLine,
                prompt: Text(L("请填写地址"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.hint),
                axis: .vertical
            )
            .font(Theme.pingfang(16))
            .foregroundStyle(Theme.title)
            .multilineTextAlignment(.trailing)
            .lineLimit(1...3)
            .focused($focusedField, equals: .address)
            .submitLabel(.done)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .textContentType(.fullStreetAddress)
            .accessibilityLabel(L("地址"))
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 14)
    }

    private var deliveryBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("配送方式"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .padding(.top, 16)
                .padding(.bottom, 12)
            HStack(spacing: 8) {
                ForEach(ShippingAddressEdits.deliveries, id: \.rawValue) { method in
                    choiceChip(method.rawValue, selected: delivery == method) {
                        delivery = method
                    }
                    .accessibilityLabel(L(method.rawValue))
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 14)
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func choiceChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L(title))
                .font(Theme.pingfang(14))
                .foregroundStyle(selected ? Color.white : Theme.title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Capsule().fill(selected ? Theme.buttonBlack : Theme.background))
                .overlay {
                    if !selected {
                        Capsule().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var defaultIsOn: Binding<Bool> {
        Binding(
            get: { isDefault },
            set: { newValue in
                if otherAddressCount == 0 {
                    isDefault = true
                } else {
                    isDefault = newValue
                }
            }
        )
    }

    private var defaultRow: some View {
        HStack(spacing: 12) {
            Text(L("设为默认"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            Toggle(L("设为默认"), isOn: defaultIsOn)
                .labelsHidden()
                .tint(Theme.buttonBlack)
                .disabled(otherAddressCount == 0)
                .accessibilityHint(L(otherAddressCount == 0 ? "只有这一条地址，会保持默认" : L("打开后，原来的默认会取消")))
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 14)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .padding(.horizontal, Theme.pageInset)
    }

    private var deleteButton: some View {
        Button(action: onDelete) {
            Text(L("删除"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L("删除后回到收货地址"))
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(L("保存"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
        .accessibilityHint(L("保存后回到收货地址"))
    }

    private func save() {
        focusedField = nil
        if let message = ShippingAddressEdits.emptyNotice(contact: contactName, address: addressLine) {
            notice = message
            return
        }
        onSave(
            ShippingAddressEdits.normalized(contactName),
            ShippingAddressEdits.normalized(addressLine),
            delivery,
            isDefault
        )
    }

    private func clearNoticeIfFilled() {
        if ShippingAddressEdits.emptyNotice(contact: contactName, address: addressLine) == nil {
            notice = nil
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(AddressFormTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onGoHome()
                        case .packages:
                            onOpenPackages()
                        case .tryOn:
                            focusedField = nil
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

    private func tabHint(_ tab: AddressFormTab) -> String {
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
}

private enum Field: Hashable {
    case contact
    case address
}

private enum AddressFormTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

#Preview(L("编辑地址")) {
    AddressFormView(
        mode: .edit(SampleData.shippingAddresses[0]),
        otherAddressCount: 1,
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onSave: { _, _, _, _ in },
        onDelete: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}

#Preview(L("新增地址")) {
    AddressFormView(
        mode: .add,
        otherAddressCount: 2,
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onSave: { _, _, _, _ in },
        onGoHome: {},
        onOpenPackages: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}
