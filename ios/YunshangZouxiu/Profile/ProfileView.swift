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
/// 右上角预约单打开预约单。
/// 查看「我的」这一版不要求登录，直接显示示例用户。底部「订单」由打开这一页的地方先确认登录。
/// 底部「试妆」不带某一套套餐，返回回到这里。
struct ProfileView: View {
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void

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
    @State private var showReservationCart = false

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
        .animation(.easeInOut(duration: 0.22), value: showMyRunways)
        .overlay {
            if showEditProfile, let profile {
                EditProfileView(
                    profile: shown(profile),
                    client: client,
                    draft: draft,
                    onBack: { showEditProfile = false },
                    onSave: { nickname in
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
        .task {
            await load()
        }
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Theme.accent)
                    .frame(width: 22, height: 22)
                    .overlay {
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white)
                    }
                Text("云裳")
                    .font(Theme.songti(18))
                    .foregroundStyle(Theme.title)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("云裳")

            Spacer(minLength: 12)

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
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    @ViewBuilder
    private var content: some View {
        if let profile, let addresses, let looks, let membership {
            let shownProfile = shown(profile)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(shownProfile)
                        .padding(.top, 12)

                    linkRow(
                        title: "会员中心",
                        trailing: membership.currentPlanName,
                        hint: "打开会员中心"
                    ) {
                        showMemberCenter = true
                    }
                    .padding(.top, 6)
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .padding(.horizontal, Theme.pageInset)

                    sectionTitle("个人信息")
                        .padding(.top, 14)

                    linkRow(
                        title: "昵称与手机号",
                        trailing: shownProfile.nickname,
                        hint: "打开编辑资料"
                    ) {
                        showEditProfile = true
                    }
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .padding(.horizontal, Theme.pageInset)
                    linkRow(
                        title: "收货地址",
                        trailing: countText(shownAddressCount(addresses), unit: "个地址"),
                        hint: "打开收货地址"
                    ) {
                        showShippingAddresses = true
                    }

                    linkRow(
                        title: "我的试妆",
                        trailing: countText(looks.tryOns.count, unit: "张"),
                        hint: "打开我的试妆"
                    ) {
                        showMyTryOns = true
                    }
                    .padding(.top, 10)
                    if !looks.tryOns.isEmpty {
                        thumbnailGrid(looks.tryOns, showsPlay: false)
                            .padding(.top, 2)
                    }

                    linkRow(
                        title: "我的走秀",
                        trailing: countText(looks.runways.count, unit: "段"),
                        hint: "打开我的走秀"
                    ) {
                        showMyRunways = true
                    }
                    .padding(.top, 16)
                    if !looks.runways.isEmpty {
                        thumbnailGrid(looks.runways, showsPlay: true)
                            .padding(.top, 2)
                    }

                    sectionTitle("帮助")
                        .padding(.top, 22)
                    linkRow(
                        title: "联系客服",
                        trailing: "工作日 9:00–18:00",
                        hint: "打开联系客服"
                    ) {
                        showContactSupport = true
                    }
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loadFailed {
            Text("这一页暂时没有加载出来")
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
                Text(profile.nickname)
                    .font(Theme.songti(22))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Text("手机号 \(profile.maskedPhone)")
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 12)

            Button {
                showEditProfile = true
            } label: {
                Text("编辑资料")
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
            .accessibilityHint("打开编辑资料")
        }
        .padding(.horizontal, Theme.pageInset)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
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
                Text(title)
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(trailing)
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
        .accessibilityHint(hint)
    }

    private func countText(_ count: Int, unit: String) -> String {
        "\(count) \(unit)"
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

            Text(item.caption)
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(showsPlay ? "\(item.caption)，视频" : item.caption)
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
                    Text(item.caption)
                        .font(Theme.pingfang(11))
                        .foregroundStyle(Theme.hint)
                        .multilineTextAlignment(.center)
                        .padding(4)
                }
            }
        }
        .background(Theme.placeholder)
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

    private func tabHint(_ tab: ProfileTab) -> String {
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

    /// 这次打开应用里保存过昵称时，盖住示例「林晚」。头像字仍是昵称的第一个字。
    /// 手机号不改。没保存过就仍是拉下来的示例。
    private func shown(_ profile: GuestProfile) -> GuestProfile {
        guard let nickname = sessionNickname.nickname else { return profile }
        return GuestProfile(nickname: nickname, maskedPhone: profile.maskedPhone)
    }

    /// 这次打开应用里改过地址时，个数用改过的那一份。没改过就用刚加载的示例条数。
    private func shownAddressCount(_ loaded: [ShippingAddress]) -> Int {
        sessionShippingAddresses.addresses?.count ?? loaded.count
    }

    private func load() async {
        loadFailed = false
        do {
            let loadedProfile = try await client.fetchPersonalProfile()
            let loadedAddresses = try await client.fetchShippingAddresses()
            let loadedLooks = try await client.fetchMyTryOnsAndRunways()
            let loadedMembership = try await client.fetchMembershipCenter()
            profile = loadedProfile
            addresses = loadedAddresses
            looks = loadedLooks
            membership = loadedMembership
        } catch {
            profile = nil
            addresses = nil
            looks = nil
            membership = nil
            loadFailed = true
        }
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
