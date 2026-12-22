import SwiftUI

/// 首页顶栏的一键切换。中文时显示 EN，英文时显示 中。
struct LanguageToggleButton: View {
    @Environment(\.languageRuntime) private var runtime

    var body: some View {
        Button {
            runtime.toggle()
        } label: {
            Text(runtime.language.toggleLabel)
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.title)
                .padding(.horizontal, 8)
                .frame(minWidth: 32, minHeight: 28)
                .overlay {
                    Capsule().stroke(Theme.line, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(runtime.language == .english ? "切换到简体中文" : "Switch to English")
        .observesLanguage()
    }
}

/// 「我的」和菜单里的语言选择。
struct LanguageChoiceRows: View {
    @Environment(\.languageRuntime) private var runtime

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            languageRow(.zhHans, title: "简体中文")
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)
            languageRow(.english, title: "English")
        }
        .observesLanguage()
    }

    private func languageRow(_ language: AppLanguage, title: String) -> some View {
        Button {
            runtime.select(language)
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Spacer(minLength: 8)
                if runtime.language == language {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(runtime.language == language ? .isSelected : [])
    }
}
