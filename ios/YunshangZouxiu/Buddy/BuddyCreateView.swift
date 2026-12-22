import SwiftUI
import UIKit

/// 发起拼拍。填写造型、日期、场次、景点、目标人数、搭子要求和发起人信息。
struct BuddyCreateView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let seed: BuddyCreateSeed
    let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onCreated: (BuddyGroupDetail) -> Void

    @Environment(\.guestSession) private var session
    @State private var lookNumber: String
    @State private var lookCard: TravelLookCard?
    @State private var date = BookingSample.defaultDate()
    @State private var sessionChoice: TravelSession = .morning
    @State private var scenicSpot = HengdianSpot.all[0]
    @State private var targetSize = 2
    @State private var requirements = ""
    @State private var guestName = ""
    @State private var phone = ""
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var clothingSize: ClothingSize = .m
    @State private var showDatePicker = false
    @State private var notice: String?
    @State private var isSubmitting = false
    @State private var created: BuddyGroupDetail?
    @State private var createdOrderNo: String?
    @State private var poster: PresentedBuddyPoster?
    @State private var showMyBookings = false
    @State private var pendingLogin: PendingLogin?
    @FocusState private var focusedField: Field?

    init(
        seed: BuddyCreateSeed,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onCreated: @escaping (BuddyGroupDetail) -> Void
    ) {
        self.seed = seed
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onCreated = onCreated
        _lookNumber = State(initialValue: seed.lookNumber)
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            if let created {
                successContent(created)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        lookPicker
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

                Button {
                    focusedField = nil
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        fillLoggedInPhone()
                        Task { await submit() }
                    }
                } label: {
                    Text(L(isSubmitting ? "正在发起" : L("发起拼拍")))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Capsule().fill(Theme.buttonBlack))
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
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
        .sheet(item: $poster) { item in
            BuddyPosterPreview(presented: item, onClose: { poster = nil })
        }
        .overlay {
            if showMyBookings {
                MyTravelBookingsView(
                    client: client,
                    draft: draft,
                    onBack: { showMyBookings = false },
                    onGoHome: {
                        showMyBookings = false
                        onBack()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .loginCover(pending: $pendingLogin, client: client)
        .task {
            await loadLook()
            fillLoggedInPhone()
        }
        .onChange(of: lookNumber) { _, _ in
            Task { await loadLook() }
        }
        .onChange(of: session.isLoggedIn) { _, loggedIn in
            if loggedIn { fillLoggedInPhone() }
        }
    }

    private enum Field: Hashable {
        case name, phone, height, weight, requirements
    }

    private var price: (solo: Int, perPerson: Int, savings: Int) {
        if let lookCard, lookCard.soloPrice > 0 {
            let buddyTotal = lookCard.buddyPrice > 0 ? lookCard.buddyPrice : lookCard.soloPrice * 2
            let perPerson = max(1, buddyTotal / 2)
            return (lookCard.soloPrice, perPerson, max(0, lookCard.soloPrice - perPerson))
        }
        let sample = BuddySampleData.lookPrice(number: lookNumber)
        return (sample.solo, sample.perPerson, sample.savings)
    }

    private var topBar: some View {
        ZStack {
            Text(L(created == nil ? "发起拼拍" : L("拼拍已发起")))
                .font(Theme.songti(18))
                .foregroundStyle(Theme.title)
            HStack {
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
            Text(L("横店约拍"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            Text(L("发起拼拍"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
            Text(L("默认妆造工作室集合，专车接驳往返景区。"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
        }
        .padding(.top, 8)
    }

    private var lookPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("造型"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .padding(.top, 18)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(SampleData.homeRunwayLooks) { look in
                        Button {
                            lookNumber = look.number
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    Theme.placeholder
                                    if UIImage(named: look.imageName) != nil {
                                        Image(look.imageName)
                                            .resizable()
                                            .scaledToFill()
                                    }
                                }
                                .frame(width: 64, height: 84)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                Text(L(look.name))
                                    .font(Theme.pingfang(12))
                                    .foregroundStyle(lookNumber == look.number ? Theme.title : Theme.secondary)
                                    .lineLimit(1)
                            }
                            .padding(6)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(lookNumber == look.number ? Theme.buttonBlack : Color.clear, lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text(Lf("拼拍单人价 %@ · 每人立省 %@", String(describing: PriceFormat.yuan(price.perPerson)), String(describing: PriceFormat.yuan(price.savings))))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.accent)
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            dateRow
            hairline
            sectionTitle(L("黄金光线场次"))
            ForEach(TravelSession.allCases) { item in
                Button {
                    sessionChoice = item
                } label: {
                    HStack {
                        Text(L(item.label))
                            .font(Theme.pingfang(15))
                            .foregroundStyle(Theme.title)
                        Spacer()
                        if sessionChoice == item {
                            Text(L("已选"))
                                .font(Theme.pingfang(13))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
            hairline
            sectionTitle(L("横店景点"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(HengdianSpot.all, id: \.self) { spot in
                        Button {
                            scenicSpot = spot
                        } label: {
                            Text(L(spot))
                                .font(Theme.pingfang(13))
                                .foregroundStyle(scenicSpot == spot ? Color.white : Theme.title)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Capsule().fill(scenicSpot == spot ? Theme.buttonBlack : Theme.background))
                                .overlay {
                                    if scenicSpot != spot {
                                        Capsule().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.bottom, 12)
            hairline
            sectionTitle(L("目标人数"))
            HStack(spacing: 10) {
                targetChip(2)
                targetChip(3)
            }
            .padding(.bottom, 12)
            hairline
            textRow(L("搭子要求"), text: $requirements, field: .requirements, placeholder: L("选填，不超过 80 字"))
            hairline
            textRow(L("姓名"), text: $guestName, field: .name, placeholder: L("请填写姓名"))
            hairline
            textRow(L("手机号"), text: $phone, field: .phone, placeholder: L("请填写手机号"), keyboard: .numberPad)
            hairline
            textRow(L("身高"), text: $heightText, field: .height, placeholder: L("厘米"), keyboard: .numberPad)
            hairline
            textRow(L("体重"), text: $weightText, field: .weight, placeholder: L("公斤"), keyboard: .numberPad)
            hairline
            HStack {
                Text(L("服装尺码"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Spacer()
                ForEach(ClothingSize.allCases) { item in
                    Button {
                        clothingSize = item
                    } label: {
                        Text(L(item.rawValue))
                            .font(Theme.pingfang(14))
                            .foregroundStyle(clothingSize == item ? Color.white : Theme.title)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(clothingSize == item ? Theme.buttonBlack : Theme.background))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private func targetChip(_ value: Int) -> some View {
        Button {
            targetSize = value
        } label: {
            Text(Lf("%@ 人", String(describing: value)))
                .font(Theme.pingfang(14))
                .foregroundStyle(targetSize == value ? Color.white : Theme.title)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background(Capsule().fill(targetSize == value ? Theme.buttonBlack : Theme.background))
                .overlay {
                    if targetSize != value {
                        Capsule().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private var dateRow: some View {
        Button {
            showDatePicker = true
        } label: {
            HStack {
                Text(L("拍摄日期"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Spacer()
                Text(L(TravelDateFormat.display(TravelDateFormat.apiString(from: date))))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
    }

    private func successContent(_ detail: BuddyGroupDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("拼拍团已发起"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
                .padding(.top, 24)
            Text(Lf("团号 %@", String(describing: detail.card.groupNo)))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            if let createdOrderNo, !createdOrderNo.isEmpty {
                Text(Lf("预约单 %@ 已生成", String(describing: createdOrderNo)))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
            }
            Text(L("把招募海报发到小红书或微信，就能继续找搭子。"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                makePoster(detail)
            } label: {
                Text(L("生成招募海报"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().stroke(Theme.buttonBlack, lineWidth: 1))
            }
            .buttonStyle(.plain)
            Button {
                onCreated(detail)
            } label: {
                Text(L("查看拼团详情"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            Button {
                LoginGate.enter(session: session, pending: $pendingLogin) {
                    showMyBookings = true
                }
            } label: {
                Text(L("查看我的预约"))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)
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
            .padding(.top, 16)
            .padding(.bottom, 12)
    }

    private func textRow(
        _ title: String,
        text: Binding<String>,
        field: Field,
        placeholder: String,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        HStack {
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
        }
        .padding(.vertical, 14)
    }

    private var hairline: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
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
                    Button(L("完成")) { showDatePicker = false }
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
            lookCard = cached
        } else {
            lookCard = await TravelLookCatalog.shared.look(number: lookNumber)
        }
        if let recommended = lookCard?.recommendedSpots.first(where: { HengdianSpot.all.contains($0) }) {
            scenicSpot = recommended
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

    private func submit() async {
        guard !isSubmitting else { return }
        let name = guestName.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = MainlandMobile.digits(from: phone)
        let height = Int(heightText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let weight = Int(weightText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let req = requirements.trimmingCharacters(in: .whitespacesAndNewlines)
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
        if req.count > 80 {
            notice = L("搭子要求请不要超过 80 个字")
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        let body = BuddyCreateBody(
            phone: digits,
            name: name,
            lookNumber: lookNumber,
            shootDate: TravelDateFormat.apiString(from: date),
            session: sessionChoice.rawValue,
            scenicSpot: scenicSpot,
            serviceMode: TravelServiceMode.studioHub.rawValue,
            hotelName: "",
            hotelRoom: "",
            heightCM: height,
            weightKG: weight,
            clothingSize: clothingSize.rawValue,
            addOnIDs: [],
            targetSize: targetSize,
            requirements: req
        )
        do {
            let result = try await TravelAPIClient.shared.createBuddyGroup(body)
            created = result.group
            createdOrderNo = result.order?.orderNo
            BuddyMembershipStore.markJoined(groupID: result.group.id, phone: digits)
            notice = nil
        } catch let TravelAPIError.hint(hint) {
            notice = hint
        } catch {
            notice = L("暂时无法发起拼拍，请稍后再试")
        }
    }

    private func makePoster(_ detail: BuddyGroupDetail) {
        guard let image = BuddyPosterRenderer.render(detail: detail) else {
            notice = L("暂时无法生成海报")
            return
        }
        poster = PresentedBuddyPoster(detail: detail, image: image)
    }
}
