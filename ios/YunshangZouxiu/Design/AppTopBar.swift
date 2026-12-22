import SwiftUI

/// 顶栏三段式：左、中、右各占自己的位置，中间标题单行缩放，避免英文变长后压到两侧按钮。
struct AppTopBar<Leading: View, Center: View, Trailing: View>: View {
    @Environment(\.languageRuntime) private var languageRuntime
    var height: CGFloat = 44
    var horizontalPadding: CGFloat = 0
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var center: () -> Center
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let _ = languageRuntime.revision
        HStack(alignment: .center, spacing: 12) {
            leading()
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            center()
                .frame(maxWidth: .infinity)
                .layoutPriority(1)
            trailing()
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
        }
        .padding(.horizontal, horizontalPadding)
        .frame(height: height)
    }
}

extension AppTopBar where Trailing == Color {
    init(
        height: CGFloat = 44,
        horizontalPadding: CGFloat = 0,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder center: @escaping () -> Center
    ) {
        self.height = height
        self.horizontalPadding = horizontalPadding
        self.leading = leading
        self.center = center
        self.trailing = { Color.clear.frame(width: 32, height: 20) }
    }
}

/// 顶栏中间标题。英文用更小字距，单行显示，必要时缩小，不截成省略号以外的重叠。
struct AppTopBarTitle: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let text: String
    var size: CGFloat = 18
    var usesSongti: Bool = true

    var body: some View {
        let _ = languageRuntime.revision
        Text(text)
            .font(usesSongti ? Theme.songti(size) : Theme.pingfang(size).weight(.medium))
            .tracking(languageRuntime.language == .english ? 0.2 : 1.2)
            .foregroundStyle(Theme.title)
            .lineLimit(1)
            .minimumScaleFactor(0.68)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

/// 多数内页中间的印章加「云裳 / Yunshang」。
struct AppTopBarBrand: View {
    @Environment(\.languageRuntime) private var languageRuntime
    var compact: Bool = false

    var body: some View {
        let _ = languageRuntime.revision
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: compact ? 2 : 3, style: .continuous)
                .fill(Theme.accent)
                .frame(width: compact ? 24 : 22, height: compact ? 24 : 22)
                .overlay {
                    if compact {
                        Text(L("云"))
                            .font(Theme.songti(16))
                            .foregroundStyle(Color.white)
                    } else {
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white)
                    }
                }
            Text(L("云裳"))
                .font(Theme.songti(compact ? 15 : 18))
                .tracking(languageRuntime.language == .english ? 0.2 : (compact ? 3 : 0))
                .foregroundStyle(Theme.title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("云裳"))
    }
}

struct AppTopBarBackButton: View {
    var size: CGFloat = 17
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(Theme.title)
                .frame(width: 32, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("返回"))
    }
}

struct AppTopBarLooksButton: View {
    let count: Int
    var compact: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(L("预约单"))
                    .font(Theme.pingfang(compact ? 12 : 14))
                    .tracking(compact ? 0.4 : 0)
                    .foregroundStyle(Theme.body)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(count)")
                    .font(Theme.pingfang(compact ? 10 : 11))
                    .foregroundStyle(Color.white)
                    .frame(minWidth: compact ? 16 : 18, minHeight: compact ? 16 : 18)
                    .padding(.horizontal, count > 9 ? 4 : 0)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Lf("预约单 %@", String(describing: count)))
    }
}

struct AppTopBarTextButton: View {
    let title: String
    var color: Color = Theme.body
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.pingfang(14))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .buttonStyle(.plain)
    }
}
