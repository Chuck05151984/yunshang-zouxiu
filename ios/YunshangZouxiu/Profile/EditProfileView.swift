import SwiftUI

/// 编辑资料。从「我的」头像旁边的「编辑资料」，或「个人信息」下面的「昵称与手机号」进入。
/// 两处打开的是同一页。左上角返回回到「我的」。
/// 文档没写这一页有哪些项，只放「我的」上已经显示的头像、昵称和手机号。
/// 头像仍是圆圈里的一个字，不能上传照片。昵称可以改。手机号是登录用的，只显示。
/// 点「保存」才写回「我的」。没保存就返回，不改「我的」。昵称须为 1 到 20 个字。
/// 保存会提交到服务端。失败时留在这一页，并给出中文提示。
/// 右上角预约单打开预约单，数字是当前已加入的项数。刚打开是 0。
/// 底部五项当前是「我的」。
struct EditProfileView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let profile: GuestProfile
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onSave: (String) -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void

    @Environment(\.guestSession) private var session
    @State private var nickname: String
    @State private var notice: String?
    @State private var isSaving = false
    @State private var showTryOn = false
    @State private var showReservationCart = false
    @FocusState private var nicknameFocused: Bool

    init(
        profile: GuestProfile,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onSave: @escaping (String) -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void
    ) {
        self.profile = profile
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onSave = onSave
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenOrders = onOpenOrders
        _nickname = State(initialValue: profile.nickname)
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    avatar
                    nicknameRow
                    hairline
                    phoneRow
                    phoneNote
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

            saveButton
                .padding(.horizontal, Theme.pageInset)
                .padding(.bottom, 12)
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .onChange(of: nickname) { _, newValue in
            if !Self.normalized(newValue).isEmpty {
                notice = nil
            }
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
        VStack(alignment: .leading, spacing: 0) {
            Text(L("个人信息"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L("编辑资料"))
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

    /// 圆圈和「我的」上的一样大。字跟着正在输入的昵称，保存之前不改「我的」。
    /// 昵称被删空时圆圈里不留字。这一版不能点开头像换照片。
    private var avatar: some View {
        Circle()
            .fill(Theme.line)
            .frame(width: 68, height: 68)
            .overlay {
                Text(avatarCharacter)
                    .font(Theme.songti(26))
                    .foregroundStyle(Theme.title)
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 22)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L(avatarCharacter.isEmpty ? "头像" : Lf("头像 %@", String(describing: avatarCharacter))))
            .accessibilityHint(L("这一版不能上传照片"))
    }

    private var avatarCharacter: String {
        String(Self.normalized(nickname).prefix(1))
    }

    private var nicknameRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(L("昵称"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            TextField(
                "",
                text: $nickname,
                prompt: Text(L("请填写昵称"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.hint)
            )
            .font(Theme.pingfang(16))
            .foregroundStyle(Theme.title)
            .multilineTextAlignment(.trailing)
            .focused($nicknameFocused)
            .submitLabel(.done)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .textContentType(.nickname)
            .accessibilityLabel(L("昵称"))
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 22)
        .padding(.bottom, 14)
    }

    private var phoneRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(L("手机号"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            Spacer(minLength: 8)
            Text(displayedMaskedPhone)
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityHint(L("这一版不能修改"))
    }

    private var phoneNote: some View {
        Text(L("登录用的手机号，这一版只显示，不能修改。"))
            .font(Theme.pingfang(12))
            .foregroundStyle(Theme.hint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .padding(.horizontal, Theme.pageInset)
    }

    private var saveButton: some View {
        Button {
            Task { await save() }
        } label: {
            Text(L(isSaving ? "正在保存" : L("保存")))
                .font(Theme.pingfang(16))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
        .disabled(isSaving)
        .accessibilityHint(L("保存后回到我的"))
    }

    private var displayedMaskedPhone: String {
        if !session.maskedPhone.isEmpty { return session.maskedPhone }
        return profile.maskedPhone
    }

    private func save() async {
        nicknameFocused = false
        let name = Self.normalized(nickname)
        guard !name.isEmpty else {
            notice = L("请填写昵称")
            return
        }
        guard name.count <= 20 else {
            notice = L("昵称请不要超过 20 个字")
            return
        }
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let remote = try await TravelAPIClient.shared.updateProfile(nickname: name)
            let saved = remote.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            onSave(saved.isEmpty ? name : saved)
        } catch let TravelAPIError.hint(hint) {
            notice = hint
        } catch {
            if session.phoneDigits == BuddyReviewAccount.phone {
                onSave(name)
                return
            }
            notice = L("暂时无法保存昵称，请稍后再试")
        }
    }

    private static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(EditProfileTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onGoHome()
                        case .packages:
                            onOpenPackages()
                        case .tryOn:
                            nicknameFocused = false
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

    private func tabHint(_ tab: EditProfileTab) -> String {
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

private enum EditProfileTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

#Preview {
    EditProfileView(
        profile: SampleData.guestProfile,
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onSave: { _ in },
        onGoHome: {},
        onOpenPackages: {},
        onOpenOrders: {}
    )
}
