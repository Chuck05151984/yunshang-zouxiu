import AuthenticationServices
import SwiftUI

/// 手机号登录。未登录就去做要登录的事时，盖在原来那一页上面。
/// 左上角返回，回到打开登录页之前的那一页，不登录。
/// 登录成功后关掉这一页，继续原来的操作。
/// 对接短信验证码。审核演示号在线上还没升级时仍可本地通过。没有底部导航，右边也没有预约单。
struct LoginView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    var onBack: () -> Void
    var onLoggedIn: () -> Void

    @Environment(\.guestSession) private var session
    @State private var phoneDigits = SampleData.sampleLoginPhone
    @State private var code = ""
    @State private var codeHint: String?
    @State private var notice: String?
    @State private var isSubmitting = false
    @State private var isSendingCode = false
    @State private var countdown = 0
    @State private var countdownTask: Task<Void, Never>?
    @State private var appleNonce = ""
    @FocusState private var focused: Field?

    init(
        client: GuestDataAccessing,
        onBack: @escaping () -> Void,
        onLoggedIn: @escaping () -> Void
    ) {
        self.client = client
        self.onBack = onBack
        self.onLoggedIn = onLoggedIn
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            ScrollView {
                form
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
    }

    private enum Field: Hashable {
        case phone
        case code
    }

    private var topBar: some View {
        AppTopBar(height: 44, horizontalPadding: Theme.pageInset) {
            AppTopBarBackButton(action: onBack)
        } center: {
            AppTopBarBrand()
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("登录"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
                .padding(.top, 28)
            Text(L("登录云裳走秀"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
                .padding(.top, 8)
            Text(L("提交预约、加入拼拍、查看订单、保存试妆和走秀时，需要先登录。"))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.secondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            fieldLabel(L("手机号"))
                .padding(.top, 36)
            TextField(
                "",
                text: phoneText,
                prompt: Text(L("请输入手机号"))
                    .font(Theme.pingfang(20))
                    .foregroundStyle(Theme.hint)
            )
            .font(Theme.pingfang(22))
            .foregroundStyle(Theme.title)
            .keyboardType(.numberPad)
            .textContentType(.telephoneNumber)
            .focused($focused, equals: .phone)
            .autocorrectionDisabled()
            .padding(.top, 8)
            .padding(.bottom, 12)
            .accessibilityLabel(L("手机号"))
            hairline

            fieldLabel(L("验证码"))
                .padding(.top, 18)
            HStack(alignment: .center, spacing: 12) {
                TextField(
                    "",
                    text: codeText,
                    prompt: Text(L("请输入验证码"))
                        .font(Theme.pingfang(16))
                        .foregroundStyle(Theme.hint)
                )
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused, equals: .code)
                .autocorrectionDisabled()
                .accessibilityLabel(L("验证码"))
                codeButton
            }
            .padding(.top, 4)
            .padding(.bottom, 12)
            hairline

            Text(L("验证码会发送到这个手机号。审核演示号可直接使用固定验证码登录。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            if let codeHint {
                Text(L(codeHint))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.updatesFrequently)
            }

            if let notice {
                Text(L(notice))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.updatesFrequently)
            }

            loginButton
                .padding(.top, 22)

            appleDivider
                .padding(.top, 22)
            appleButton
                .padding(.top, 16)
        }
    }

    private var appleDivider: some View {
        HStack(spacing: 12) {
            hairline
            Text(L("或"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
            hairline
        }
    }

    private var appleButton: some View {
        SignInWithAppleButton(.signIn) { request in
            focused = nil
            notice = nil
            let nonce = AppleSignInNonce.random()
            appleNonce = nonce
            request.requestedScopes = [.fullName, .email]
            request.nonce = AppleSignInNonce.sha256(nonce)
        } onCompletion: { result in
            Task { await handleApple(result) }
        }
        .signInWithAppleButtonStyle(.black)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .environment(\.locale, languageRuntime.language == .english ? Locale(identifier: "en") : Locale(identifier: "zh-Hans"))
        .accessibilityLabel(L("通过 Apple 登录"))
        .disabled(isSubmitting)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(L(title))
            .font(Theme.pingfang(13))
            .foregroundStyle(Theme.hint)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }

    private var codeButton: some View {
        Button {
            focused = nil
            Task { await requestCode() }
        } label: {
            Text(L(codeButtonTitle))
                .font(Theme.pingfang(13))
                .foregroundStyle(countdown > 0 || isSendingCode ? Theme.hint : Theme.body)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Capsule().fill(Theme.background))
                .overlay {
                    Capsule().stroke(Theme.secondary.opacity(0.35), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(countdown > 0 || isSendingCode)
        .accessibilityHint(L("向这个手机号发送验证码"))
    }

    private var codeButtonTitle: String {
        if isSendingCode { return L("正在发送") }
        if countdown > 0 { return Lf("%@ 秒后重发", String(describing: countdown)) }
        return L("获取验证码")
    }

    private var loginButton: some View {
        Button {
            focused = nil
            Task { await submitLogin() }
        } label: {
            Text(L("登录"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(Theme.buttonBlack))
        }
        .buttonStyle(.plain)
    }

    private var phoneText: Binding<String> {
        Binding(
            get: { MainlandMobile.grouped(phoneDigits) },
            set: { phoneDigits = MainlandMobile.digits(from: $0) }
        )
    }

    private var codeText: Binding<String> {
        Binding(
            get: { code },
            set: { code = String($0.filter(\.isNumber).prefix(6)) }
        )
    }

    private func requestCode() async {
        notice = nil
        let digits = phoneDigits
        if digits.isEmpty {
            notice = L("请输入手机号")
            return
        }
        guard countdown == 0, !isSendingCode else { return }
        isSendingCode = true
        defer { isSendingCode = false }
        do {
            codeHint = try await client.requestVerificationCode(phoneDigits: digits)
            startCountdown()
        } catch GuestLoginError.invalidPhone {
            codeHint = nil
            notice = L("请输入 11 位手机号")
        } catch GuestLoginError.hint(let hint) {
            codeHint = nil
            notice = hint
        } catch {
            codeHint = nil
            notice = L("暂时无法获取验证码")
        }
    }

    private func startCountdown() {
        countdownTask?.cancel()
        countdown = 60
        countdownTask = Task { @MainActor in
            while countdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                countdown -= 1
            }
        }
    }

    private func submitLogin() async {
        guard !isSubmitting else { return }
        notice = nil
        let digits = phoneDigits
        if digits.isEmpty {
            notice = L("请输入手机号")
            return
        }
        if code.isEmpty {
            notice = L("请输入验证码")
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let login = try await client.login(phoneDigits: digits, code: code)
            session.signIn(login)
            onLoggedIn()
        } catch GuestLoginError.invalidPhone {
            notice = L("请输入 11 位手机号")
        } catch GuestLoginError.incorrectCode {
            notice = L("验证码不正确")
        } catch GuestLoginError.hint(let hint) {
            notice = hint
        } catch {
            notice = L("暂时无法登录")
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) async {
        guard !isSubmitting else { return }
        switch result {
        case .failure(let error):
            if let authError = error as? ASAuthorizationError, authError.code == .canceled {
                return
            }
            notice = L("暂时无法通过 Apple 登录")
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8),
                  !identityToken.isEmpty else {
                notice = L("Apple 登录凭证无效")
                return
            }
            let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let name = AppleSignInNonce.displayName(from: credential.fullName)
            isSubmitting = true
            defer { isSubmitting = false }
            do {
                let login = try await client.loginWithApple(
                    identityToken: identityToken,
                    authorizationCode: code,
                    nonce: appleNonce,
                    fullName: name
                )
                session.signIn(login)
                onLoggedIn()
            } catch GuestLoginError.hint(let hint) {
                notice = hint
            } catch {
                notice = L("暂时无法通过 Apple 登录")
            }
        }
    }
}

/// 把登录页盖在当前这一页上。返回就拿掉，不继续原来的操作。
private struct LoginCover: ViewModifier {
    @Environment(\.languageRuntime) private var languageRuntime
    @Binding var pending: PendingLogin?
    let client: GuestDataAccessing

    func body(content: Content) -> some View {
        let _ = languageRuntime.revision
        content
            .overlay {
                if let pending {
                    LoginView(
                        client: client,
                        onBack: { self.pending = nil },
                        onLoggedIn: {
                            let resume = pending.resume
                            self.pending = nil
                            resume()
                        }
                    )
                    .transition(.move(edge: .trailing))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: pending?.id)
    }
}

extension View {
    func loginCover(pending: Binding<PendingLogin?>, client: GuestDataAccessing) -> some View {
        modifier(LoginCover(pending: pending, client: client))
    }
}

#Preview {
    LoginView(client: SampleGuestDataAccess(), onBack: {}, onLoggedIn: {})
}
