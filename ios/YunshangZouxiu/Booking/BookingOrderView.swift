import SwiftUI
import UIKit

/// 预约下单。从套餐详情、造型清单或试妆结果的「预约这套」进来。
/// 左上角返回回到进来的那一页。右上角预约单打开预约单，数字跟已加入的项目数量一致。
/// 点「提交订单」时，没登录先打开登录页。登录后回到这一页，已填内容还在，再提交。
/// 第一版不接支付，也不接服务端。
/// 提交成功后留在这一页，提示「已提交预约」，不另做成功页，也不自动跳到订单。
/// 这笔预约会记进这次打开应用的「我的订单」，客人再点底部「订单」就能看到。
/// 套餐费用和押金分开显示，不加在一起。
struct BookingOrderView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let subject: BookingSubject
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void

    @State private var date = BookingSample.defaultDate()
    @State private var timeSlot: BookingTimeSlot = .morning
    @State private var size: ClothingSize = .m
    @State private var delivery: DeliveryMethod = .hotel
    @State private var contactName = BookingSample.contactName
    @State private var phone = BookingSample.maskedPhone
    @State private var address = BookingSample.address
    @State private var showDatePicker = false
    @State private var notice: String?
    @State private var isSubmitting = false
    @State private var showTryOn = false
    @State private var showOrders = false
    @State private var showProfile = false
    @State private var showReservationCart = false
    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?
    @FocusState private var focusedField: Field?

    init(
        subject: BookingSubject,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void = {}
    ) {
        self.subject = subject
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
    }

    var body: some View {
        let _ = languageRuntime.revision
        if let lookNumber = subject.lookNumber, !lookNumber.isEmpty {
            TravelBookingView(
                subject: subject,
                lookNumber: lookNumber,
                client: client,
                draft: draft,
                onBack: onBack,
                onGoHome: onGoHome,
                onOpenPackages: onOpenPackages
            )
        } else {
            rentalBody
        }
    }

    private var rentalBody: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    summary
                    form
                }
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 16)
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

            submitButton
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 12)
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .sheet(isPresented: $showDatePicker) {
            dateSheet
        }
        .overlay {
            if showTryOn {
                TryOnView(
                    presetPackageID: subject.packageID,
                    client: client,
                    draft: draft,
                    onBack: { showTryOn = false },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenOrders: {
                        LoginGate.enter(session: session, pending: $pendingLogin) {
                            showOrders = true
                        }
                    },
                    onOpenProfile: { showProfile = true }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showTryOn)
        .overlay {
            if showOrders {
                OrdersView(
                    client: client,
                    draft: draft,
                    onGoHome: onGoHome,
                    onOpenPackages: { showOrders = false },
                    onOpenProfile: {
                        showOrders = false
                        showProfile = true
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showOrders)
        .overlay {
            if showProfile {
                ProfileView(
                    client: client,
                    draft: draft,
                    onGoHome: onGoHome,
                    onOpenPackages: { showProfile = false },
                    onOpenOrders: {
                        LoginGate.enter(session: session, pending: $pendingLogin) {
                            showProfile = false
                            showOrders = true
                        }
                    }
                )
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
        .task {
            await loadProfile()
        }
        .onAppear {
            if subject.isFullyBooked {
                notice = L("这套已约满，暂时不能预约")
            }
        }
        .onChange(of: session.isLoggedIn) { _, loggedIn in
            if loggedIn {
                fillLoggedInContact()
            }
        }
        .onChange(of: session.didDeleteAccount) { _, deleted in
            if deleted {
                discardEnteredDetails()
            }
        }
    }

    private enum Field: Hashable {
        case contact
        case address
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("预约下单"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            Text(L("填写预约"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
        }
        .padding(.top, 8)
    }

    private var summary: some View {
        HStack(alignment: .center, spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 4) {
                Text(L(subject.name))
                    .font(Theme.pingfang(16))
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.title)
                    .lineLimit(2)
                Text(L(subject.detailLine))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(PriceFormat.yuan(subject.packageFee))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
        }
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
    }

    private var thumbnail: some View {
        let width: CGFloat = 64
        let height: CGFloat = 80
        return ZStack {
            Theme.placeholder
            if UIImage(named: subject.imageName) != nil {
                Image(subject.imageName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityHidden(true)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            dateRow
                .padding(.top, 18)
            hairline
            sectionTitle(L("时段"))
            HStack(spacing: 10) {
                ForEach(BookingTimeSlot.allCases) { slot in
                    choiceChip(slot.rawValue, selected: timeSlot == slot) {
                        timeSlot = slot
                    }
                    .accessibilityLabel(Lf("时段 %@", String(describing: slot.rawValue)))
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 14)
            hairline
            sectionTitle(L("尺码"))
            HStack(spacing: 12) {
                ForEach(ClothingSize.allCases) { item in
                    sizeCircle(item)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 14)
            hairline
            sectionTitle(L("配送方式"))
            HStack(spacing: 8) {
                ForEach([DeliveryMethod.hotel, .home, .storePickup], id: \.rawValue) { method in
                    choiceChip(method.rawValue, selected: delivery == method) {
                        delivery = method
                    }
                    .accessibilityLabel(L(method.rawValue))
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 4)
            hairline
            textRow(L("联系人"), text: $contactName, field: .contact, placeholder: L("请填写"))
            hairline
            valueRow(L("手机号"), value: phone)
            hairline
            textRow(L("地址"), text: $address, field: .address, placeholder: L("请填写"))
            hairline
            valueRow(L("套餐费用"), value: PriceFormat.yuan(subject.packageFee))
            hairline
            valueRow(L("押金"), value: PriceFormat.yuan(subject.depositAmount))
            Text(L("押金与套餐费用分开收取。衣服归还并检查后，按情况退还。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }

    private var dateRow: some View {
        Button {
            focusedField = nil
            showDatePicker = true
        } label: {
            HStack(spacing: 12) {
                Text(L("日期"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Spacer(minLength: 8)
                Text(L(BookingSample.dateLabel(for: date)))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.title)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.hint)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Lf("日期 %@", String(describing: BookingSample.dateLabel(for: date))))
        .accessibilityHint(L("轻点修改日期"))
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(L(title))
            .font(Theme.pingfang(16))
            .foregroundStyle(Theme.title)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 16)
            .padding(.bottom, 12)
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

    private func sizeCircle(_ item: ClothingSize) -> some View {
        let selected = size == item
        return Button {
            size = item
        } label: {
            Text(L(item.rawValue))
                .font(Theme.pingfang(14))
                .foregroundStyle(selected ? Color.white : Theme.title)
                .frame(width: 40, height: 40)
                .background(Circle().fill(selected ? Theme.buttonBlack : Theme.background))
                .overlay {
                    if !selected {
                        Circle().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Lf("尺码 %@", String(describing: item.rawValue)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func textRow(
        _ title: String,
        text: Binding<String>,
        field: Field,
        placeholder: String
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(L(title))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            TextField(
                "",
                text: text,
                prompt: Text(L(placeholder))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.hint)
            )
            .font(Theme.pingfang(15))
            .foregroundStyle(Theme.title)
            .multilineTextAlignment(.trailing)
            .focused($focusedField, equals: field)
            .submitLabel(.done)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func valueRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(L(title))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            Spacer(minLength: 8)
            Text(L(value))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }

    private var submitLooksReady: Bool {
        !subject.isFullyBooked
    }

    private var submitButton: some View {
        Button {
            focusedField = nil
            LoginGate.enter(session: session, pending: $pendingLogin) {
                Task { await submit() }
            }
        } label: {
            Text(L("提交订单"))
                .font(Theme.pingfang(16))
                .foregroundStyle(submitLooksReady ? Color.white : Theme.hint)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(submitLooksReady ? Theme.buttonBlack : Theme.line))
        }
        .buttonStyle(.plain)
        .disabled(!submitLooksReady)
        .accessibilityHint(L(submitLooksReady ? "提交后留在这一页" : L("这套已约满")))
    }

    private var dateSheet: some View {
        NavigationStack {
            DatePicker(
                L("日期"),
                selection: $date,
                in: BookingSample.startOfToday...,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(Theme.buttonBlack)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .padding()
            .navigationTitle(L("选择日期"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("完成")) {
                        showDatePicker = false
                    }
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(BookingTab.allCases) { tab in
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

    private func tabHint(_ tab: BookingTab) -> String {
        switch tab {
        case .runway:
            return L("回到首页")
        case .packages:
            return L("当前页面")
        case .tryOn:
            return subject.packageID == nil ? L("打开试妆") : L("打开试妆，并选中这套")
        case .orders:
            return L("打开我的订单")
        case .profile:
            return L("打开我的")
        }
    }

    /// 注销之后，这一页如果还开着，把这次填写的联系人、电话、地址和提交提示清掉。
    /// 回到刚打开时的示例。不关掉这一页，也不改这一页原来的样子。
    private func discardEnteredDetails() {
        date = BookingSample.defaultDate()
        timeSlot = .morning
        size = .m
        delivery = .hotel
        contactName = BookingSample.contactName
        phone = BookingSample.maskedPhone
        address = BookingSample.address
        showDatePicker = false
        focusedField = nil
        isSubmitting = false
        notice = subject.isFullyBooked ? L("这套已约满，暂时不能预约") : nil
    }

    /// 已登录时预填当前账号的昵称和手机号。未登录仍用原来的示例联系人。
    private func loadProfile() async {
        if session.isLoggedIn {
            fillLoggedInContact()
            return
        }
        guard let profile = try? await client.fetchPersonalProfile() else { return }
        if contactName == BookingSample.contactName {
            contactName = profile.nickname
        }
        if phone == BookingSample.maskedPhone {
            phone = profile.maskedPhone
        }
    }

    private func fillLoggedInContact() {
        guard let login = session.login else { return }
        if contactName == BookingSample.contactName || contactName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            contactName = login.nickname
        }
        if phone == BookingSample.maskedPhone || phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            phone = login.phoneDigits
        }
    }

    private func submit() async {
        guard !isSubmitting else { return }
        guard !subject.isFullyBooked else {
            notice = L("这套已约满，暂时不能预约")
            return
        }
        let name = contactName.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !place.isEmpty else {
            notice = L("请填写联系人和地址")
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        let submission = ReservationSubmission(
            subjectName: subject.name,
            packageID: subject.packageID,
            imageName: subject.imageName,
            detailLine: subject.detailLine,
            addOnNames: subject.addOns.map(\.name),
            date: date,
            timeLabel: timeSlot.rawValue,
            size: size.rawValue,
            delivery: delivery,
            contactName: name,
            phone: phone,
            address: place,
            packageFee: subject.packageFee,
            depositAmount: subject.depositAmount
        )
        do {
            let receipt = try await client.submitReservation(submission)
            notice = receipt.orderStatus == .reserved ? L("已提交预约") : L("暂时无法提交预约")
        } catch {
            notice = L("暂时无法提交预约")
        }
    }
}

/// 只画在预约下单底部。设计图上当前是「套餐」。
private enum BookingTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

#Preview {
    BookingOrderView(
        subject: .package(SampleData.experiencePackages[1], addOns: []),
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {}
    )
}
