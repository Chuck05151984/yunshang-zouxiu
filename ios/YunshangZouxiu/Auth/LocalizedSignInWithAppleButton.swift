import AuthenticationServices
import SwiftUI
import UIKit

/// 应用内切换语言时，系统 `SignInWithAppleButton` 仍跟手机系统语言走。
/// 这里按苹果按钮规范自绘：黑底、白苹果标、官方标题。中文仍是「通过 Apple 登录」，英文是「Sign in with Apple」。
struct LocalizedSignInWithAppleButton: View {
    @Environment(\.languageRuntime) private var languageRuntime
    var onRequest: (ASAuthorizationAppleIDRequest) -> Void
    var onCompletion: (Result<ASAuthorization, Error>) -> Void

    @StateObject private var controller = AppleSignInController()

    var body: some View {
        let _ = languageRuntime.revision
        Button(action: start) {
            HStack(spacing: 8) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 19, weight: .medium))
                    .accessibilityHidden(true)
                Text(AppleSignInButtonCopy.title(language: languageRuntime.language))
                    .font(.system(size: 19, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppleSignInButtonCopy.title(language: languageRuntime.language))
        .accessibilityAddTraits(.isButton)
    }

    private func start() {
        controller.start(configure: onRequest, completion: onCompletion)
    }
}

/// 拉起系统的 Sign in with Apple 授权页。
final class AppleSignInController: NSObject, ObservableObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var completion: ((Result<ASAuthorization, Error>) -> Void)?
    private var authorizationController: ASAuthorizationController?

    func start(
        configure: (ASAuthorizationAppleIDRequest) -> Void,
        completion: @escaping (Result<ASAuthorization, Error>) -> Void
    ) {
        self.completion = completion
        let request = ASAuthorizationAppleIDProvider().createRequest()
        configure(request)
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        authorizationController = controller
        controller.performRequests()
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        finish(.success(authorization))
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        finish(.failure(error))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return key
        }
        if let first = scenes.flatMap(\.windows).first {
            return first
        }
        return ASPresentationAnchor()
    }

    private func finish(_ result: Result<ASAuthorization, Error>) {
        let callback = completion
        completion = nil
        authorizationController = nil
        callback?(result)
    }
}
