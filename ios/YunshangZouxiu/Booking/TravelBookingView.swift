import SwiftUI
import UIKit

/// 1.1a 横店旅拍预约单。从造型清单「预约这套」进来。
/// 字段与服务端提交预约一致。提交成功后展示订单号和待确认，并可打开「我的预约」。
struct TravelBookingView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let subject: BookingSubject
    let lookNumber: String
    let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void

    @Environment(\.guestSession) private var session
    @State private var lookCard: TravelLookCard?
    @State private var date = BookingSample.defaultDate()
    @State private var sessionChoice: TravelSession = .morning
    @State private var scenicSpot = HengdianSpot.all[0]
    @State private var serviceMode: TravelServiceMode = .studioHub
    @State private var guestName = ""
    @State private var phone = ""
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var clothingSize: ClothingSize = .m
    @State private var hotelName = ""
    @State private var hotelRoom = ""
    @State private var selectedAddOnIDs: Set<String> = []
    @State private var showDatePicker = false
    @State private var notice: String?
    @State private var isSubmitting = false
    @State private var submittedOrder: TravelBookingOrder?
    @State private var showMyBookings = false
    @State private var pendingLogin: PendingLogin?
    @State private var buddyCreate: BuddyCreateSeed?
    @FocusState private var focusedField: Field?

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            if let submittedOrder {
                successContent(submittedOrder)
            } else {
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
                }

                submitButton
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .sheet(isPresented: $showDatePicker) {
            dateSheet
        }
        .overlay {
            if showMyBookings {
                MyTravelBookingsView(
                    client: client,
                    draft: draft,
                    onBack: { showMyBookings = false },
                    onGoHome: {
                        showMyBookings = false
                        onGoHome()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showMyBookings)
        .fullScreenCover(item: $buddyCreate) { seed in
            BuddyCreateView(
                seed: seed,
                client: client,
                draft: draft,
                onBack: { buddyCreate = nil },
                onCreated: { _ in
                    buddyCreate = nil
                }
            )
        }
        .loginCover(pending: $pendingLogin, client: client)
        .task {
            await loadLook()
            fillLoggedInPhone()
        }
        .onChange(of: session.isLoggedIn) { _, loggedIn in
            if loggedIn {
                fillLoggedInPhone()
            }
        }
        .onChange(of: session.didDeleteAccount) { _, deleted in
            if deleted {
                resetForm()
            }
        }
    }

    private enum Field: Hashable {
        case name, phone, height, weight, hotel, room
    }

    private var addOns: [TravelAddOn] {
        if let remote = lookCard?.package.addOns, !remote.isEmpty {
            return remote
        }
        return SampleData.packageAddOns.map { TravelAddOn(id: $0.id, name: $0.name, price: $0.price) }
    }

    private var spots: [String] {
        let recommended = lookCard?.recommendedSpots.filter { HengdianSpot.all.contains($0) } ?? []
        var ordered = recommended
        for spot in HengdianSpot.all where !ordered.contains(spot) {
            ordered.append(spot)
        }
        return ordered
    }

    private var soloPrice: Int {
        if let price = lookCard?.soloPrice, price > 0 { return price }
        if let price = subjectLook?.soloPrice, price > 0 { return price }
        return subject.packageFee
    }

    private var hotelVIPPrice: Int {
        lookCard?.hotelVIPPrice ?? subjectLook?.hotelVIPPrice ?? 0
    }

    private var subjectLook: RunwayLook? {
        SampleData.homeRunwayLooks.first { $0.number == lookNumber }
    }

    private var selectedAddOns: [TravelAddOn] {
        addOns.filter { selectedAddOnIDs.contains($0.id) }
    }

    private var addOnTotal: Int {
        var total = selectedAddOns.reduce(0) { $0 + $1.price }
        if serviceMode == .hotelVIP {
            total += hotelVIPPrice
        }
        return total
    }

    private var grandTotal: Int {
        soloPrice + addOnTotal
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
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("横店旅拍"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            Text(L("填写预约"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
            HStack(spacing: 10) {
                Text(L("单人预约"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Theme.buttonBlack))
                Button {
                    buddyCreate = BuddyCreateSeed(lookNumber: lookNumber)
                } label: {
                    Text(L("发起拼拍"))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.title)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().stroke(Theme.buttonBlack, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("切换到拼拍模式"))
            }
            .padding(.top, 8)
        }
        .padding(.top, 8)
    }

    private var summary: some View {
        HStack(alignment: .center, spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 4) {
                Text(L(lookCard?.name ?? subject.name))
                    .font(Theme.pingfang(16))
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.title)
                    .lineLimit(2)
                Text(L(summaryLine))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(PriceFormat.yuan(soloPrice))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
        }
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
    }

    private var summaryLine: String {
        var parts: [String] = []
        if let minutes = lookCard?.durationMinutes, minutes > 0 {
            parts.append(Lf("妆造约 %@ 分钟", String(describing: minutes)))
        }
        if let spots = lookCard?.recommendedSpots, !spots.isEmpty {
            parts.append(spots.joined(separator: "、"))
        }
        if parts.isEmpty {
            return subject.detailLine
        }
        return parts.joined(separator: " · ")
    }

    private var thumbnail: some View {
        let width: CGFloat = 64
        let height: CGFloat = 80
        let imageName = lookCard?.imageName.isEmpty == false ? lookCard!.imageName : subject.imageName
        return ZStack {
            Theme.placeholder
            if UIImage(named: imageName) != nil {
                Image(imageName)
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
            sectionTitle(L("黄金光线场次"))
            VStack(alignment: .leading, spacing: 10) {
                ForEach(TravelSession.allCases) { item in
                    sessionRow(item)
                }
            }
            Text(L("建议避开中午高温暴晒，选择清晨或日落前后拍摄。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 14)
            hairline
            sectionTitle(L("横店景点"))
            FlexibleChipWrap(items: spots, selected: scenicSpot) { scenicSpot = $0 }
                .padding(.bottom, 14)
            hairline
            sectionTitle(L("服务方式"))
            VStack(alignment: .leading, spacing: 10) {
                serviceRow(.studioHub, note: L("妆造工作室集合，专车接驳往返景区"))
                serviceRow(.hotelVIP, note: hotelVIPPrice > 0 ? Lf("上门妆造，加价 %@", String(describing: PriceFormat.yuan(hotelVIPPrice))) : L("上门妆造"))
            }
            .padding(.bottom, 8)
            if serviceMode == .hotelVIP {
                hairline
                textRow(L("酒店名称"), text: $hotelName, field: .hotel, placeholder: L("请填写酒店名称"), keyboard: .default)
                hairline
                textRow(L("房间备注"), text: $hotelRoom, field: .room, placeholder: L("选填"), keyboard: .default)
            }
            hairline
            textRow(L("姓名"), text: $guestName, field: .name, placeholder: L("请填写姓名"), keyboard: .default)
            hairline
            textRow(L("手机号"), text: $phone, field: .phone, placeholder: L("请填写手机号"), keyboard: .numberPad)
            hairline
            textRow(L("身高"), text: $heightText, field: .height, placeholder: L("厘米"), keyboard: .numberPad)
            hairline
            textRow(L("体重"), text: $weightText, field: .weight, placeholder: L("公斤"), keyboard: .numberPad)
            hairline
            sectionTitle(L("服装尺码"))
            HStack(spacing: 12) {
                ForEach(ClothingSize.allCases) { item in
                    sizeCircle(item)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 14)
            hairline
            sectionTitle(L("可选加项"))
            VStack(spacing: 0) {
                ForEach(addOns) { item in
                    addOnRow(item)
                }
            }
            .padding(.bottom, 8)
            hairline
            priceCard
                .padding(.top, 16)
        }
    }

    private var dateRow: some View {
        Button {
            focusedField = nil
            showDatePicker = true
        } label: {
            HStack(spacing: 12) {
                Text(L("拍摄日期"))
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
        .accessibilityLabel(Lf("拍摄日期 %@", String(describing: BookingSample.dateLabel(for: date))))
    }

    private func sessionRow(_ item: TravelSession) -> some View {
        let selected = sessionChoice == item
        return Button {
            sessionChoice = item
        } label: {
            HStack {
                Text(L(item.label))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.title)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.buttonBlack : Theme.hint)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func serviceRow(_ mode: TravelServiceMode, note: String) -> some View {
        let selected = serviceMode == mode
        return Button {
            serviceMode = mode
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.buttonBlack : Theme.hint)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L(mode == .studioHub ? "妆造工作室集合 + 专车接驳" : mode.label))
                        .font(Theme.pingfang(15))
                        .foregroundStyle(Theme.title)
                    Text(L(note))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func addOnRow(_ item: TravelAddOn) -> some View {
        let selected = selectedAddOnIDs.contains(item.id)
        return Button {
            if selected {
                selectedAddOnIDs.remove(item.id)
            } else {
                selectedAddOnIDs.insert(item.id)
            }
        } label: {
            HStack {
                Text(L(item.name))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.title)
                Spacer()
                Text(PriceFormat.yuan(item.price))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.buttonBlack : Theme.hint)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var priceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("透明全包价"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            priceLine(L("基础价"), soloPrice)
            if serviceMode == .hotelVIP, hotelVIPPrice > 0 {
                priceLine(L("酒店上门妆造"), hotelVIPPrice)
            }
            ForEach(selectedAddOns) { item in
                priceLine(item.name, item.price)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack {
                Text(L("总价"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Spacer()
                Text(PriceFormat.yuan(grandTotal))
                    .font(Theme.pingfang(18))
                    .foregroundStyle(Theme.title)
            }
            Text(L("包含汉服租赁、妆造、专车接驳、拍摄与成片。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("1.1a 暂不在线收款，提交后锁定档期等待顾问确认。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(Theme.placeholder)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func priceLine(_ title: String, _ value: Int) -> some View {
        HStack {
            Text(L(title))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
            Spacer()
            Text(PriceFormat.yuan(value))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.title)
        }
    }

    private func successContent(_ order: TravelBookingOrder) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("预约已提交"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
                .padding(.top, 24)
            Text(Lf("订单号 %@", String(describing: order.orderNo)))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            Text(L(order.displayStatusLabel))
                .font(Theme.pingfang(14))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.accent))
            Text(L("顾问确认档期后，会安排妆造工作室集合和拍摄行程。"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                LoginGate.enter(session: session, pending: $pendingLogin) {
                    showMyBookings = true
                }
            } label: {
                Text(L("查看我的预约"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 20)
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(L(title))
            .font(Theme.pingfang(16))
            .foregroundStyle(Theme.title)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 16)
            .padding(.bottom, 12)
    }

    private func sizeCircle(_ item: ClothingSize) -> some View {
        let selected = clothingSize == item
        return Button {
            clothingSize = item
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
        placeholder: String,
        keyboard: UIKeyboardType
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
            .keyboardType(keyboard)
            .focused($focusedField, equals: field)
            .submitLabel(.done)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
        }
        .padding(.vertical, 14)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }

    private var submitButton: some View {
        Button {
            focusedField = nil
            LoginGate.enter(session: session, pending: $pendingLogin) {
                fillLoggedInPhone()
                Task { await submit() }
            }
        } label: {
            Text(L(isSubmitting ? "正在提交" : L("提交预约")))
                .font(Theme.pingfang(16))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
    }

    private var dateSheet: some View {
        NavigationStack {
            DatePicker(
                L("拍摄日期"),
                selection: $date,
                in: BookingSample.startOfToday...,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(Theme.buttonBlack)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .padding()
            .navigationTitle(L("选择拍摄日期"))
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

    private func loadLook() async {
        if let cached = TravelLookCatalog.shared.cached(number: lookNumber) {
            apply(card: cached)
            return
        }
        if let remote = await TravelLookCatalog.shared.look(number: lookNumber) {
            apply(card: remote)
            return
        }
        if let first = spots.first {
            scenicSpot = first
        }
    }

    private func apply(card: TravelLookCard) {
        lookCard = card
        if let recommended = card.recommendedSpots.first(where: { HengdianSpot.all.contains($0) }) {
            scenicSpot = recommended
        } else if let first = spots.first {
            scenicSpot = first
        }
    }

    private func fillLoggedInPhone() {
        if phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let digits = session.login?.phoneDigits {
            phone = digits
        }
        if guestName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let nickname = session.login?.nickname, !nickname.isEmpty {
                guestName = nickname
            }
        }
    }

    private func resetForm() {
        date = BookingSample.defaultDate()
        sessionChoice = .morning
        serviceMode = .studioHub
        guestName = ""
        phone = ""
        heightText = ""
        weightText = ""
        clothingSize = .m
        hotelName = ""
        hotelRoom = ""
        selectedAddOnIDs = []
        notice = nil
        submittedOrder = nil
        isSubmitting = false
        showMyBookings = false
    }

    private func submit() async {
        guard !isSubmitting else { return }
        let name = guestName.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = MainlandMobile.digits(from: phone)
        let height = Int(heightText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let weight = Int(weightText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let hotel = hotelName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            notice = L("请填写姓名")
            return
        }
        if !MainlandMobile.isValid(digits) {
            notice = L("请填写正确的手机号")
            return
        }
        if height < 100 || height > 220 {
            notice = L("请填写身高，单位厘米")
            return
        }
        if weight < 30 || weight > 150 {
            notice = L("请填写体重，单位公斤")
            return
        }
        if serviceMode == .hotelVIP && hotel.isEmpty {
            notice = L("酒店上门妆造请填写酒店名称")
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        let body = TravelOrderCreateBody(
            phone: digits,
            name: name,
            lookNumber: lookNumber,
            packageID: subject.packageID ?? "",
            bookingMode: TravelBookingMode.solo,
            shootDate: TravelDateFormat.apiString(from: date),
            session: sessionChoice.rawValue,
            scenicSpot: scenicSpot,
            serviceMode: serviceMode.rawValue,
            hotelName: hotel,
            hotelRoom: hotelRoom.trimmingCharacters(in: .whitespacesAndNewlines),
            heightCM: height,
            weightKG: weight,
            clothingSize: clothingSize.rawValue,
            addOnIDs: selectedAddOns.map(\.id)
        )
        do {
            let order = try await TravelAPIClient.shared.createOrder(body)
            submittedOrder = order
            notice = nil
        } catch let TravelAPIError.hint(hint) {
            notice = hint
        } catch {
            notice = L("暂时无法提交预约，请稍后再试")
        }
    }
}

/// 景点选项可能超过一行，按行排开。
private struct FlexibleChipWrap: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let items: [String]
    let selected: String
    var onSelect: (String) -> Void

    var body: some View {
        let _ = languageRuntime.revision
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { item in
                        Button {
                            onSelect(item)
                        } label: {
                            Text(L(item))
                                .font(Theme.pingfang(14))
                                .foregroundStyle(selected == item ? Color.white : Theme.title)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(Capsule().fill(selected == item ? Theme.buttonBlack : Theme.background))
                                .overlay {
                                    if selected != item {
                                        Capsule().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected == item ? .isSelected : [])
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var rows: [[String]] {
        var result: [[String]] = []
        var current: [String] = []
        for item in items {
            current.append(item)
            if current.count == 2 {
                result.append(current)
                current = []
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }
}
