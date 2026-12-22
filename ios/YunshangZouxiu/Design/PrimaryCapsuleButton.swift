import SwiftUI

/// 主按钮：黑底白字的胶囊。首页用在「查看这套」。
struct PrimaryCapsuleButton: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let title: String
    var showsPlus: Bool = false
    let action: () -> Void

    var body: some View {
        let _ = languageRuntime.revision
        Button(action: action) {
            HStack(spacing: 16) {
                Text(L(title))
                if showsPlus {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .regular))
                }
            }
            .font(Theme.pingfang(13))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .background(Theme.buttonBlack)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
