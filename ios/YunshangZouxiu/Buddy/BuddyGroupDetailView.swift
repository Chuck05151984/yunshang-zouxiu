import SwiftUI
import UIKit

/// 拼团详情。展示造型、场次、景点、拼拍价、脱敏成员和集合接驳说明。
/// 招募中且本人未加入时可一键加入；已加入可退出。
struct BuddyGroupDetailView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let initial: BuddyGroupDetail
    let usingFallback: Bool
    let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onChanged: () -> Void

    @Environment(\.guestSession) private var session
    @State private var detail: BuddyGroupDetail
    @State private var guestName = ""
    @State private var phone = ""
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var clothingSize: ClothingSize = .m
    @State private var notice: String?
    @State private var isSubmitting = false
    @State private var showJoinForm = false
    @State private var showLeaveConfirm = false
    @State private var showMyBookings = false
    @State private var joinedOrderNo: String?
    @State private var pendingLogin: PendingLogin?
    @State private var poster: PresentedBuddyPoster?
    @FocusState private var focusedField: Field?

    init(
        initial: BuddyGroupDetail,
        usingFallback: Bool,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onChanged: @escaping () -> Void
    ) {
        self.initial = initial
        self.usingFallback = usingFallback
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onChanged = onChanged
        _detail = State(initialValue: initial)
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    lookBlock
                    priceBlock
                    memberBlock
                    meetBlock
                    if showJoinForm {
                        joinForm
                    }
                    if let notice {
                        Text(L(notice))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.body)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 12)
                    }
                    if joinedOrderNo != nil {
                        Button {
                            LoginGate.enter(session: session, pending: $pendingLogin) {
                                showMyBookings = true
                            }
                        } label: {
                            Text(L("查看我的预约"))
                                .font(Theme.pingfang(15))
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 10)
                    }
                }
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            actionBar
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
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
        .animation(.easeInOut(duration: 0.22), value: showMyBookings)
        .sheet(item: $poster) { item in
            BuddyPosterPreview(presented: item, onClose: { poster = nil })
        }
        .alert(L("退出拼拍"), isPresented: $showLeaveConfirm) {
            Button(L("再想想"), role: .cancel) {}
            Button(L("确认退出"), role: .destructive) {
                Task { await leave() }
            }
        } message: {
            Text(L("退出后会释放名额，对应预约单也会取消。确定退出这个拼拍团吗？"))
        }
        .loginCover(pending: $pendingLogin, client: client)
        .task {
            fillLoggedInPhone()
            await refresh()
        }
        .onChange(of: session.isLoggedIn) { _, loggedIn in
            if loggedIn { fillLoggedInPhone() }
        }
    }

    private enum Field: Hashable {
        case name, phone, height, weight
    }

    private var alreadyJoined: Bool {
        guard let phone = session.login?.phoneDigits else { return false }
        return BuddyMembershipStore.hasJoined(groupID: detail.id, phone: phone)
    }

    private var topBar: some View {
        ZStack {
            Text(L("拼团详情"))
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
            Text(Lf("团号 %@", String(describing: detail.card.groupNo)))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            Text(L(detail.card.displayLookName))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
            HStack(spacing: 8) {
                Text(L(detail.card.status))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.accent))
                Text(L(detail.card.remainLabel))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.top, 8)
    }

    private var lookBlock: some View {
        HStack(alignment: .top, spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 6) {
                Text("\(detail.card.shootDateLabel) · \(detail.card.displaySessionLabel)")
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.title)
                Text(L(detail.card.scenicSpot))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                Text(Lf("发起人 %@", String(describing: detail.card.initiatorName)))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.hint)
                if !detail.card.requirements.isEmpty {
                    Text(Lf("搭子要求：%@", String(describing: detail.card.requirements)))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 16)
    }

    private var thumbnail: some View {
        ZStack {
            Theme.placeholder
            if UIImage(named: detail.displayImageName) != nil {
                Image(detail.displayImageName)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(width: 84, height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityHidden(true)
    }

    private var priceBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("拼拍价明细"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            priceLine(L("单人原价"), detail.card.priceDetail.soloPrice)
            priceLine(L("拼拍单人价"), detail.card.priceDetail.buddyPrice)
            HStack {
                Text(L("每人立省"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                Spacer()
                Text(PriceFormat.yuan(detail.card.priceDetail.savings))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.accent)
            }
            if !detail.card.priceDetail.note.isEmpty {
                Text(L(detail.card.priceDetail.note))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(Theme.placeholder)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.top, 18)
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

    private var memberBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("已加入成员"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            if detail.members.isEmpty {
                Text(L("还没有成员信息"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.hint)
            } else {
                ForEach(detail.members) { member in
                    HStack {
                        Text(L(member.displayName))
                            .font(Theme.pingfang(15))
                            .foregroundStyle(Theme.title)
                        Spacer()
                        Text(L(member.role))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
        }
        .padding(.top, 20)
    }

    private var meetBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("妆造工作室集合 + 专车接驳"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            if !detail.studioHub.isEmpty {
                Text(L(detail.studioHub))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.body)
            }
            if !detail.studioAddress.isEmpty {
                Text(L(detail.studioAddress))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.secondary)
            }
            if !detail.meetTime.isEmpty {
                Text(Lf("建议到达 %@", String(describing: detail.meetTime)))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.secondary)
            }
            Text(L(detail.shuttleNote.isEmpty ? "专车接驳往返妆造工作室与拍摄景点。" : detail.shuttleNote))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !detail.timeline.isEmpty {
                ForEach(detail.timeline) { step in
                    HStack {
                        Text(L(step.name))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.body)
                        Spacer()
                        Text(step.time)
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
        }
        .padding(.top, 20)
    }

    private var joinForm: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("填写加入信息"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .padding(.top, 20)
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
                            .overlay {
                                if clothingSize != item {
                                    Circle().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private var actionBar: some View {
        VStack(spacing: 10) {
            Button {
                makePoster()
            } label: {
                Text(L("生成招募海报"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().stroke(Theme.buttonBlack, lineWidth: 1))
            }
            .buttonStyle(.plain)

            if alreadyJoined {
                Button {
                    showLeaveConfirm = true
                } label: {
                    Text(L(isSubmitting ? "正在退出" : L("退出拼拍")))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Capsule().fill(Theme.buttonBlack))
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
            } else if detail.card.isRecruiting {
                Button {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        fillLoggedInPhone()
                        if showJoinForm {
                            Task { await join() }
                        } else {
                            showJoinForm = true
                        }
                    }
                } label: {
                    Text(L(joinButtonTitle))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Capsule().fill(Theme.buttonBlack))
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
            }
        }
    }

    private var joinButtonTitle: String {
        if isSubmitting { return L("正在加入") }
        return showJoinForm ? L("确认加入拼拍") : L("一键加入拼拍")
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

    private func refresh() async {
        guard !usingFallback else { return }
        do {
            detail = try await TravelAPIClient.shared.fetchBuddyGroup(id: detail.id)
        } catch {
            // 详情刷新失败时继续显示已经打开的内容。
        }
    }

    private func makePoster() {
        guard let image = BuddyPosterRenderer.render(detail: detail) else {
            notice = L("暂时无法生成海报")
            return
        }
        poster = PresentedBuddyPoster(detail: detail, image: image)
    }

    private func join() async {
        guard !isSubmitting else { return }
        if usingFallback {
            notice = L("当前是示例拼拍团，连上服务后才能加入。")
            return
        }
        let name = guestName.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = MainlandMobile.digits(from: phone)
        let height = Int(heightText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let weight = Int(weightText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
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
        isSubmitting = true
        defer { isSubmitting = false }
        let body = BuddyJoinBody(
            phone: digits,
            name: name,
            serviceMode: TravelServiceMode.studioHub.rawValue,
            hotelName: "",
            hotelRoom: "",
            heightCM: height,
            weightKG: weight,
            clothingSize: clothingSize.rawValue,
            addOnIDs: []
        )
        do {
            let result = try await TravelAPIClient.shared.joinBuddyGroup(id: detail.id, body: body)
            detail = result.group
            BuddyMembershipStore.markJoined(groupID: detail.id, phone: digits)
            joinedOrderNo = result.order?.orderNo
            showJoinForm = false
            if let orderNo = result.order?.orderNo, !orderNo.isEmpty {
                notice = Lf("已加入拼拍，预约单 %@ 已生成。", String(describing: orderNo))
            } else {
                notice = L("已加入拼拍，预约单已生成。")
            }
            onChanged()
        } catch let TravelAPIError.hint(hint) {
            if hint.contains(L("不能重复加入")) {
                BuddyMembershipStore.markJoined(groupID: detail.id, phone: digits)
            }
            notice = hint
        } catch {
            notice = L("暂时无法加入拼拍，请稍后再试")
        }
    }

    private func leave() async {
        guard !isSubmitting else { return }
        if usingFallback {
            notice = L("当前是示例拼拍团，连上服务后才能退出。")
            return
        }
        guard let digits = session.login?.phoneDigits else {
            notice = L("请先登录")
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let result = try await TravelAPIClient.shared.leaveBuddyGroup(id: detail.id, phone: digits)
            detail = result.group
            BuddyMembershipStore.markLeft(groupID: detail.id, phone: digits)
            notice = result.hint.isEmpty ? L("已退出拼拍") : result.hint
            joinedOrderNo = nil
            onChanged()
        } catch let TravelAPIError.hint(hint) {
            notice = hint
        } catch {
            notice = L("暂时无法退出拼拍，请稍后再试")
        }
    }
}
