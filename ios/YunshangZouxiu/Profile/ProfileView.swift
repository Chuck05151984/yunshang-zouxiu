import SwiftUI
import UIKit

/// 我的。设计图没有返回，所以这里不加返回。
/// 资料下方是「会员中心」，点了打开会员中心，返回回到这里。浏览不要求登录。
/// 「我的试妆」打开保存过的试妆，返回回到这里。缩略图仍用已验收的造型图。
/// 「我的走秀」打开保存过的走秀，返回回到这里。缩略图仍用已验收的凤冠仪成，不改成列表里的实景。
/// 「编辑资料」和「昵称与手机号」都打开同一页编辑资料，不另做页面。左上角返回回到这里。
/// 保存后，这里的昵称、头像字，以及「昵称与手机号」右边的昵称，改成刚保存的。没保存就返回，这里不变。
/// 「收货地址」打开收货地址，返回回到这里。这次改过的地址个数会显示在这一行。
/// 「联系客服」打开联系客服，返回回到这里。
/// 「联系客服」下面是「账号」，一行朱红色的「注销账号」。点了从底部弹出确认。
/// 点「取消」、点变暗的地方，或把顶部灰条向下拖，只关掉确认层，什么都不清。
/// 点「确认注销」后，先带着当前登录凭证请求服务端注销。服务端确认成功后，才清掉这次打开应用里的登录、保存过的昵称、改过的收货地址、会员开通或续费、这次提交的预约，以及预约单里还没提交的项目。失败时保持登录，并给出提示。
/// 「我的」未登录时：头像是「云」，名字是「未登录」，副标题是「登录后可查看个人资料、预约与约拍」。
/// 「去登录」打开手机号登录。登录成功回到这里，显示当前账号的真实昵称和脱敏手机号。
/// 没登录就返回，仍停在未登录的「我的」。未登录仍可浏览会员中心、试妆、走秀和联系客服。
/// 点「编辑资料」「我的预约」时先登录。
/// 右上角预约单打开预约单。
/// 底部「订单」由打开这一页的地方先确认登录。
/// 底部「试妆」不带某一套套餐，返回回到这里。
struct ProfileView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void

    @Environment(\.guestSession) private var session
    @Environment(\.sessionNickname) private var sessionNickname
    @Environment(\.sessionShippingAddresses) private var sessionShippingAddresses

    @State private var profile: GuestProfile?
    @State private var addresses: [ShippingAddress]?
    @State private var looks: MySavedLooks?
    @State private var membership: MembershipCenter?
    @State private var loadFailed = false
    @State private var showTryOn = false
    @State private var showMyTryOns = false
    @State private var showMyRunways = false
    @State private var showMemberCenter = false
    @State private var showEditProfile = false
    @State private var showShippingAddresses = false
    @State private var showContactSupport = false
    @State private var showMyBookings = false
    @State private var showReservationCart = false
    @State private var showDeleteConfirm = false
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?
    @State private var pendingLogin: PendingLogin?

    init(
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void
    ) {
        self.client = client
        self.draft = draft
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenOrders = onOpenOrders
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            content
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
                    onOpenProfile: { showTryOn = false }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showTryOn)
        .onChange(of: showTryOn) { _, showing in
            if !showing {
                Task { await load() }
            }
        }
        .overlay {
            if showMemberCenter {
                MemberCenterView(
                    client: client,
                    draft: draft,
                    onBack: { showMemberCenter = false },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenOrders: onOpenOrders
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showMemberCenter)
        .overlay {
            if showMyTryOns {
                MyTryOnView(
                    client: client,
                    draft: draft,
                    onBack: { showMyTryOns = false },
                    onGoHome: {
                        showMyTryOns = false
                        onGoHome()
                    },
                    onOpenPackages: {
                        showMyTryOns = false
                        onOpenPackages()
                    },
                    onOpenTryOn: {
                        showMyTryOns = false
                        showTryOn = true
                    },
                    onOpenOrders: {
                        showMyTryOns = false
                        onOpenOrders()
                    },
                    onOpenProfile: {
                        showMyTryOns = false
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showMyTryOns)
        .onChange(of: showMyTryOns) { _, showing in
            if !showing {
                Task { await load() }
            }
        }
        .overlay {
            if showMyRunways {
                MyRunwayView(
                    client: client,
                    draft: draft,
                    onBack: { showMyRunways = false },
                    onGoHome: {
                        showMyRunways = false
                        onGoHome()
                    },
                    onOpenPackages: {
                        showMyRunways = false
                        onOpenPackages()
                    },
                    onOpenTryOn: {
                        showMyRunways = false
                        showTryOn = true
                    },
                    onOpenOrders: {
                        showMyRunways = false
                        onOpenOrders()
                    },
                    onOpenProfile: {
                        showMyRunways = false
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .onChange(of: showMyRunways) { _, showing in
            if !showing {
                Task { await load() }
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showMyRunways)
        .overlay {
            if showEditProfile, session.isLoggedIn {
                EditProfileView(
                    profile: shownProfile,
                    client: client,
                    draft: draft,
                    onBack: { showEditProfile = false },
                    onSave: { nickname in
                        session.updateNickname(nickname)
                        sessionNickname.nickname = nickname
                        showEditProfile = false
                    },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenOrders: onOpenOrders
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showEditProfile)
        .overlay {
            if showShippingAddresses {
                ShippingAddressView(
                    client: client,
                    draft: draft,
                    onBack: { showShippingAddresses = false },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenOrders: onOpenOrders
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showShippingAddresses)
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
        .overlay {
            if showContactSupport {
                ContactSupportView(
                    client: client,
                    draft: draft,
                    onBack: { showContactSupport = false },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenOrders: onOpenOrders
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showContactSupport)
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
            }
        )
        .overlay {
            ZStack(alignment: .bottom) {
                if showDeleteConfirm {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if !isDeletingAccount {
                                showDeleteConfirm = false
                                deleteAccountError = nil
                            }
                        }
                        .transition(.opacity)
                        .accessibilityHidden(true)
                    DeleteAccountConfirmCover(
                        isDeleting: isDeletingAccount,
                        errorMessage: deleteAccountError,
                        onConfirm: { confirmDeleteAccount() },
                        onCancel: {
                            guard !isDeletingAccount else { return }
                            showDeleteConfirm = false
                            deleteAccountError = nil
                        }
                    )
                    .transition(.move(edge: .bottom))
                }
            }
            .allowsHitTesting(showDeleteConfirm)
            .animation(.easeInOut(duration: 0.28), value: showDeleteConfirm)
        }
        .loginCover(pending: $pendingLogin, client: client)
        .task {
            await load()
        }
        .onChange(of: session.isLoggedIn) { _, _ in
            Task { await load() }
        }
        .onChange(of: session.accountID) { _, _ in
            Task { await load() }
        }
    }

    private var shownProfile: GuestProfile {
        if let login = session.login {
            return GuestProfile(nickname: login.nickname, maskedPhone: login.maskedPhone)
        }
        return GuestProfile(nickname: L("未登录"), maskedPhone: "")
    }

    private var topBar: some View {
        AppTopBar(height: 44, horizontalPadding: Theme.pageInset) {
            AppTopBarBrand()
        } center: {
            Color.clear.frame(width: 1, height: 1)
        } trailing: {
            AppTopBarLooksButton(count: draft.count) {
                showReservationCart = true
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !session.isLoggedIn {
            loggedOutContent
        } else if let addresses, let looks, let membership {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(shownProfile)
                        .padding(.top, 12)

                    linkRow(
                        title: L("会员中心"),
                        trailing: membership.currentPlanName,
                        hint: L("打开会员中心")
                    ) {
                        showMemberCenter = true
                    }
                    .padding(.top, 6)
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .padding(.horizontal, Theme.pageInset)
                    linkRow(
                        title: L("我的预约"),
                        trailing: L("横店旅拍"),
                        hint: L("打开我的预约")
                    ) {
                        LoginGate.enter(session: session, pending: $pendingLogin) {
                            showMyBookings = true
                        }
                    }
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .padding(.horizontal, Theme.pageInset)

                    sectionTitle(L("个人信息"))
                        .padding(.top, 14)

                    linkRow(
                        title: L("昵称与手机号"),
                        trailing: shownProfile.nickname,
                        hint: L("打开编辑资料")
                    ) {
                        LoginGate.enter(session: session, pending: $pendingLogin) {
                            showEditProfile = true
                        }
                    }
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .padding(.horizontal, Theme.pageInset)
                    linkRow(
                        title: L("收货地址"),
                        trailing: countText(shownAddressCount(addresses), unit: "个地址"),
                        hint: L("打开收货地址")
                    ) {
                        showShippingAddresses = true
                    }

                    linkRow(
                        title: L("我的试妆"),
                        trailing: countText(looks.tryOns.count, unit: "张"),
                        hint: L("打开我的试妆")
                    ) {
                        showMyTryOns = true
                    }
                    .padding(.top, 10)
                    if looks.tryOns.isEmpty {
                        emptyLookHint(L("还没有保存过的试妆"))
                    } else {
                        thumbnailGrid(looks.tryOns, showsPlay: false)
                            .padding(.top, 2)
                    }

                    linkRow(
                        title: L("我的走秀"),
                        trailing: countText(looks.runways.count, unit: "段"),
                        hint: L("打开我的走秀")
                    ) {
                        showMyRunways = true
                    }
                    .padding(.top, 16)
                    if looks.runways.isEmpty {
                        emptyLookHint(L("还没有保存过的走秀"))
                    } else {
                        thumbnailGrid(looks.runways, showsPlay: true)
                            .padding(.top, 2)
                    }

                    sectionTitle(L("帮助"))
                        .padding(.top, 22)
                    linkRow(
                        title: L("联系客服"),
                        trailing: L("工作日 9:00–18:00"),
                        hint: L("打开联系客服")
                    ) {
                        showContactSupport = true
                    }

                    languageSection

                    accountSection
                }
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loadFailed {
            Text(L("这一页暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            placeholder
        }
    }

    private func header(_ profile: GuestProfile) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Circle()
                .fill(Theme.line)
                .frame(width: 68, height: 68)
                .overlay {
                    Text(profile.avatarCharacter)
                        .font(Theme.songti(26))
                        .foregroundStyle(Theme.title)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(L(profile.nickname))
                    .font(Theme.songti(22))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Text(profile.maskedPhone.isEmpty ? L("通过 Apple 登录") : Lf("手机号 %@", String(describing: profile.maskedPhone)))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 12)

            Button {
                LoginGate.enter(session: session, pending: $pendingLogin) {
                    showEditProfile = true
                }
            } label: {
                Text(L("编辑资料"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Theme.background)
                    .clipShape(Capsule())
                    .overlay {
                        Capsule().stroke(Theme.whisper, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHint(L("打开编辑资料"))
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(L(text))
            .font(Theme.pingfang(13))
            .foregroundStyle(Theme.hint)
            .padding(.horizontal, Theme.pageInset)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    /// 这些行在设计图上有箭头。
    /// 「会员中心」打开会员中心。「我的试妆」打开保存过的试妆。「我的走秀」打开保存过的走秀。
    /// 「收货地址」打开收货地址。「联系客服」打开联系客服。
    /// 「昵称与手机号」打开同一页编辑资料，不另做页面。
    private func linkRow(
        title: String,
        trailing: String,
        hint: String,
        action: @escaping () -> Void = {}
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(L(title))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(L(trailing))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.hint)
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(L(hint))
    }

    private func emptyLookHint(_ text: String) -> some View {
        Text(L(text))
            .font(Theme.pingfang(13))
            .foregroundStyle(Theme.hint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 6)
    }

    private func countText(_ count: Int, unit: String) -> String {
        if LanguageStore.shared.language == .english {
            switch unit {
            case "个地址":
                return count == 1 ? "1 address" : "\(count) addresses"
            case "张":
                return count == 1 ? "1 photo" : "\(count) photos"
            case "段":
                return count == 1 ? "1 clip" : "\(count) clips"
            default:
                return "\(count) \(L(unit))"
            }
        }
        return "\(count) \(unit)"
    }

    private var thumbnailColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ]
    }

    private func thumbnailGrid(_ items: [ProfileThumbnail], showsPlay: Bool) -> some View {
        LazyVGrid(columns: thumbnailColumns, alignment: .leading, spacing: 12) {
            ForEach(items) { item in
                thumbnail(item, showsPlay: showsPlay)
            }
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func thumbnail(_ item: ProfileThumbnail, showsPlay: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                thumbnailImage(item)
                if showsPlay {
                    Circle()
                        .fill(Color.white.opacity(0.92))
                        .frame(width: 34, height: 34)
                        .overlay {
                            Image(systemName: "play.fill")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.title)
                                .offset(x: 1)
                        }
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 136)
            .clipped()

            Text(L(item.caption))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(showsPlay ? Lf("%@，视频", String(describing: L(item.caption))) : L(item.caption))
    }

    private func thumbnailImage(_ item: ProfileThumbnail) -> some View {
        GeometryReader { geo in
            if UIImage(named: item.imageName) != nil {
                Image(item.imageName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .clipped()
            } else {
                ZStack {
                    Theme.placeholder
                    Text(L(item.caption))
                        .font(Theme.pingfang(11))
                        .foregroundStyle(Theme.hint)
                        .multilineTextAlignment(.center)
                        .padding(4)
                }
            }
        }
        .background(Theme.placeholder)
    }

    /// 未登录的「我的」。可继续浏览会员、试妆、走秀和客服；个人资料和预约要先登录。
    private var loggedOutContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                loggedOutHeader
                    .padding(.top, 12)

                if session.didDeleteAccount {
                    Text(L("账号已注销"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .background(Theme.placeholder)
                        .padding(.horizontal, Theme.pageInset)
                        .padding(.top, 20)
                        .accessibilityAddTraits(.isStaticText)
                }

                if let membership {
                    linkRow(
                        title: L("会员中心"),
                        trailing: membership.currentPlanName,
                        hint: L("打开会员中心")
                    ) {
                        showMemberCenter = true
                    }
                    .padding(.top, 6)
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .padding(.horizontal, Theme.pageInset)
                }

                linkRow(
                    title: L("我的预约"),
                    trailing: L("登录后查看"),
                    hint: L("打开我的预约")
                ) {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        showMyBookings = true
                    }
                }
                .padding(.top, membership == nil ? 10 : 0)

                sectionTitle(L("个人信息"))
                    .padding(.top, 14)
                linkRow(
                    title: L("昵称与手机号"),
                    trailing: L("登录后查看"),
                    hint: L("打开编辑资料")
                ) {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        showEditProfile = true
                    }
                }
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                    .padding(.horizontal, Theme.pageInset)
                if let addresses {
                    linkRow(
                        title: L("收货地址"),
                        trailing: countText(shownAddressCount(addresses), unit: "个地址"),
                        hint: L("打开收货地址")
                    ) {
                        showShippingAddresses = true
                    }
                }

                if let looks {
                    linkRow(
                        title: L("我的试妆"),
                        trailing: countText(looks.tryOns.count, unit: "张"),
                        hint: L("打开我的试妆")
                    ) {
                        showMyTryOns = true
                    }
                    .padding(.top, 10)
                    if looks.tryOns.isEmpty {
                        emptyLookHint(L("登录后可查看自己保存的试妆"))
                    } else {
                        thumbnailGrid(looks.tryOns, showsPlay: false)
                            .padding(.top, 2)
                    }

                    linkRow(
                        title: L("我的走秀"),
                        trailing: countText(looks.runways.count, unit: "段"),
                        hint: L("打开我的走秀")
                    ) {
                        showMyRunways = true
                    }
                    .padding(.top, 16)
                    if looks.runways.isEmpty {
                        emptyLookHint(L("登录后可查看自己保存的走秀"))
                    } else {
                        thumbnailGrid(looks.runways, showsPlay: true)
                            .padding(.top, 2)
                    }
                }

                sectionTitle(L("帮助"))
                    .padding(.top, 22)
                linkRow(
                    title: L("联系客服"),
                    trailing: L("工作日 9:00–18:00"),
                    hint: L("打开联系客服")
                ) {
                    showContactSupport = true
                }
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                    .padding(.horizontal, Theme.pageInset)

                languageSection
            }
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L("语言"))
                .padding(.top, 22)
            LanguageChoiceRows()
        }
    }

    private var loggedOutHeader: some View {
        HStack(alignment: .center, spacing: 14) {
            Circle()
                .fill(Theme.line)
                .frame(width: 68, height: 68)
                .overlay {
                    Text(L("云"))
                        .font(Theme.songti(26))
                        .foregroundStyle(Theme.title)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(L("未登录"))
                    .font(Theme.songti(22))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Text(L("登录后可查看个人资料、预约与约拍"))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            Button {
                pendingLogin = PendingLogin(resume: {})
            } label: {
                Text(L("去登录"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
            .accessibilityHint(L("打开手机号登录"))
        }
        .padding(.horizontal, Theme.pageInset)
    }

    /// 联系客服下面的「账号」。已登录时可退出登录或注销账号。
    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)
            sectionTitle(L("账号"))
                .padding(.top, 14)
            Button {
                session.signOut()
                sessionNickname.nickname = nil
            } label: {
                HStack(spacing: 6) {
                    Text(L("退出登录"))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.body)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Theme.hint)
                }
                .padding(.horizontal, Theme.pageInset)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("退出当前登录"))
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)
            Button {
                deleteAccountError = nil
                showDeleteConfirm = true
            } label: {
                HStack(spacing: 6) {
                    Text(L("注销账号"))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Theme.hint)
                }
                .padding(.horizontal, Theme.pageInset)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("打开确认注销"))
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)
        }
    }

    /// 先请求服务端注销。成功后才清掉这次打开应用里属于这个账号的内容，「我的」变成未登录。
    /// 试妆和走秀的示例没有另一份内存记录，这里不改示例。页面在未登录时先不显示，再次登录后示例会重新出现。
    /// 还开着的试妆照片和预约下单填写，由那两页自己丢掉。
    private func confirmDeleteAccount() {
        guard !session.didDeleteAccount, session.isLoggedIn, !isDeletingAccount else { return }
        isDeletingAccount = true
        deleteAccountError = nil
        Task { @MainActor in
            defer { isDeletingAccount = false }
            do {
                try await TravelAPIClient.shared.deleteAccount()
            } catch {
                deleteAccountError = L("暂时无法注销账号，请稍后再试")
                return
            }
            session.deleteAccount()
            sessionNickname.nickname = nil
            sessionShippingAddresses.addresses = nil
            SessionMembership.shared.clear()
            SubmittedReservations.clear()
            draft.clear()
            showReservationCart = false
            showDeleteConfirm = false
            deleteAccountError = nil
        }
    }

    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Circle()
                    .fill(Theme.placeholder)
                    .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(width: 72, height: 18)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(width: 148, height: 12)
                }
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 16)

            ForEach(0 ..< 4, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.placeholder)
                    .frame(height: 18)
                    .padding(.horizontal, Theme.pageInset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(ProfileTab.allCases) { tab in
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

    private func tabHint(_ tab: ProfileTab) -> String {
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

    /// 已登录时显示当前账号的真实昵称和脱敏手机号，不用示例「林晚」。
    private func shown(_ profile: GuestProfile) -> GuestProfile {
        if session.isLoggedIn {
            return shownProfile
        }
        return profile
    }

    /// 这次打开应用里改过地址时，个数用改过的那一份。没改过就用刚加载的示例条数。
    private func shownAddressCount(_ loaded: [ShippingAddress]) -> Int {
        sessionShippingAddresses.addresses?.count ?? loaded.count
    }

    private func load() async {
        loadFailed = false
        do {
            let loadedAddresses = try await client.fetchShippingAddresses()
            let loadedLooks = try await client.fetchMyTryOnsAndRunways()
            let loadedMembership = try await client.fetchMembershipCenter()
            addresses = loadedAddresses
            looks = loadedLooks
            membership = loadedMembership
            if session.isLoggedIn {
                await syncRemoteProfile()
                profile = shownProfile
            } else {
                profile = nil
            }
        } catch {
            profile = nil
            addresses = nil
            looks = nil
            membership = nil
            loadFailed = true
        }
    }

    /// 进入「我的」或登录成功后，向服务端同步真实资料。失败时继续用会话里已保存的昵称和手机号。
    private func syncRemoteProfile() async {
        guard session.isLoggedIn else { return }
        do {
            let remote = try await TravelAPIClient.shared.fetchProfile()
            let phone = remote.phone.isEmpty ? session.phoneDigits : remote.phone
            let account = remote.accountID.isEmpty ? session.accountID : remote.accountID
            session.applyProfile(
                nickname: GuestProfileIdentity.resolvedNickname(phone: phone.isEmpty ? account : phone, serverNickname: remote.nickname),
                maskedPhone: GuestProfileIdentity.resolvedMaskedPhone(phone: phone, serverMasked: remote.maskedPhone),
                phoneDigits: phone
            )
            sessionNickname.nickname = session.nickname
        } catch {
            sessionNickname.nickname = session.nickname
        }
    }
}

/// 从底部弹出的注销确认。点「取消」、点变暗的地方，或把灰条向下拖，都不清资料。
private struct DeleteAccountConfirmCover: View {
    @Environment(\.languageRuntime) private var languageRuntime
    var isDeleting: Bool
    var errorMessage: String?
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
            Text(L("账号"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            Text(L("确认注销账号"))
                .font(Theme.songti(26))
                .foregroundStyle(Theme.title)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text(L("注销后，这个账号在应用里的资料会被清除，包括昵称、收货地址、保存的试妆和走秀、会员记录，以及这次提交的预约。注销后不能恢复。"))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.body)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
            Text(L("注销会删除服务器上的账号和登录状态。如果使用了通过 Apple 登录，还会撤销本应用的授权。本机上这个账号的资料也会被清除，且不能恢复。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            if let errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    .accessibilityAddTraits(.isStaticText)
            }

            Button(action: onConfirm) {
                Text(L(isDeleting ? "正在注销" : "确认注销"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            .disabled(isDeleting)
            .padding(.top, 22)
            .accessibilityHint(L("清除这次打开应用期间的登录和资料"))

            Button(action: onCancel) {
                Text(L("取消"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Capsule().fill(Theme.background))
                    .overlay {
                        Capsule().stroke(Theme.hint, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .disabled(isDeleting)
            .padding(.top, 12)
            .accessibilityHint(L("不清除资料"))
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
                        if !isDeleting, value.translation.height > 48 {
                            onCancel()
                        }
                    }
            )
            .accessibilityHidden(true)
    }
}

private enum ProfileTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

#Preview {
    ProfileView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onGoHome: {},
        onOpenPackages: {},
        onOpenOrders: {}
    )
}
