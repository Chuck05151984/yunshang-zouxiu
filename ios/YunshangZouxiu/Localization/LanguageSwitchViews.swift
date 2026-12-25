import SwiftUI

/// 「我的」和菜单里的语言选择。打开菜单就能看见。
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
