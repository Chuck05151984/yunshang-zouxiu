import Foundation
import Observation
import SwiftUI

/// 界面用来刷新的语言状态。改语言后当前页立刻重画，不用重启。
@Observable
final class LanguageRuntime {
    static let shared = LanguageRuntime()

    private(set) var language: AppLanguage
    private(set) var revision = 0

    init(store: LanguageStore = .shared) {
        language = store.language
    }

    func select(_ language: AppLanguage) {
        LanguageStore.shared.select(language)
        self.language = language
        revision += 1
    }

    func toggle() {
        select(language == .english ? .zhHans : .english)
    }
}

private struct LanguageRuntimeKey: EnvironmentKey {
    static let defaultValue = LanguageRuntime.shared
}

extension EnvironmentValues {
    var languageRuntime: LanguageRuntime {
        get { self[LanguageRuntimeKey.self] }
        set { self[LanguageRuntimeKey.self] = newValue }
    }
}

/// 让当前视图跟着语言重画。
struct ObservesLanguage: ViewModifier {
    @Environment(\.languageRuntime) private var runtime

    func body(content: Content) -> some View {
        let _ = runtime.revision
        content
            .environment(\.locale, Locale(identifier: runtime.language.localeIdentifier))
    }
}

extension View {
    func observesLanguage() -> some View {
        modifier(ObservesLanguage())
    }
}
