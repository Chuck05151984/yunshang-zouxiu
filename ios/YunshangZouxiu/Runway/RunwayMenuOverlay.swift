import SwiftUI

/// 首页菜单里的入口。套餐打开套餐列表，仪式专区打开仪式专区，合作地点打开合作地点，试妆打开试妆页，剧集同款打开剧集同款，订单打开我的订单，我的打开我的。
enum HomeMenuDestination: String, CaseIterable, Identifiable {
    case packages = "套餐"
    case buddyPlaza = "约拍搭子"
    case ceremonies = "仪式专区"
    case places = "合作地点"
    case tryOn = "试妆"
    case dramaLooks = "剧集同款"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

struct RunwayMenuOverlay: View {
    @Environment(\.languageRuntime) private var languageRuntime
    var onClose: () -> Void
    var onSelect: (HomeMenuDestination) -> Void

    var body: some View {
        let _ = languageRuntime.revision
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Text(L("云裳走秀"))
                    .font(Theme.songti(22))
                    .tracking(3)
                    .foregroundStyle(Theme.title)
                HStack {
                    Button(action: onClose) {
                        Text(L("关闭"))
                            .font(Theme.pingfang(14))
                            .foregroundStyle(Theme.body)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 8)
            .frame(height: 44)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(HomeMenuDestination.allCases) { destination in
                    Button {
                        onSelect(destination)
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L(destination.rawValue))
                                .font(Theme.pingfang(16))
                                .foregroundStyle(Theme.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 18)
                            Rectangle()
                                .fill(Theme.line)
                                .frame(height: 1)
                        }
                    }
                    .buttonStyle(MenuRowButtonStyle())
                }
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 24)

            VStack(alignment: .leading, spacing: 0) {
                Text(L("语言"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.hint)
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.top, 18)
                LanguageChoiceRows()
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}

private struct MenuRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.45 : 1)
    }
}
