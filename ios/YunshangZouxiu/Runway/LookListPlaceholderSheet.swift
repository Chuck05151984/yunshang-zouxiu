import SwiftUI

/// 造型清单的预留位置。清单里的服装、加入预约单，属于下一个功能。
/// 首页只负责打开它，并把当前定格的造型交过来。
struct LookListPlaceholderSheet: View {
    let look: RunwayLook
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .light))
                        .foregroundStyle(Theme.body)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭")
            }
            .padding(.trailing, 8)
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("造型清单，\(look.name)")
        .presentationDetents([.fraction(0.8)])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(16)
    }
}
