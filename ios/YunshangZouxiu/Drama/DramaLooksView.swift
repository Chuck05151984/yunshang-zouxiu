import SwiftUI
import UIKit

/// 剧集同款。从首页菜单「剧集同款」进来，浏览不用登录。左上角返回回到首页。
/// 底部仍是走秀、套餐、试妆、订单、我的，这一页五项都不高亮。
/// 右上角预约单打开预约单，数字跟已加入的数量一致。
/// 搜索只看剧名。没有对上的名字时，提示「没有找到这部剧」，下面仍是热门剧集。
struct DramaLooksView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @State private var query = ""
    @State private var catalog: [DramaSeries]?
    @State private var displayed: [DramaSeries]?
    @State private var missed = false
    @State private var loadFailed = false
    @State private var searchGeneration = 0
    @State private var openedDramaID: String?
    @State private var showReservationCart = false
    @FocusState private var searchFocused: Bool
    @State private var pendingLogin: PendingLogin?

    init(
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenTryOn: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.client = client
        self.draft = draft
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenTryOn = onOpenTryOn
        self.onOpenOrders = onOpenOrders
        self.onOpenProfile = onOpenProfile
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            DramaTopBar(draft: draft, onBack: onGoHome, onOpenCart: { showReservationCart = true })
            header
                .padding(.top, 4)
            searchRow
                .padding(.top, 14)
            listBody
            DramaBottomBar(
                pendingLogin: $pendingLogin,
                onGoHome: onGoHome,
                onOpenPackages: onOpenPackages,
                onOpenTryOn: onOpenTryOn,
                onOpenOrders: onOpenOrders,
                onOpenProfile: onOpenProfile
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .task {
            await apply(query)
        }
        .onChange(of: query) { _, newValue in
            Task { await apply(newValue) }
        }
        .overlay {
            if let openedDramaID {
                DramaDetailView(
                    dramaID: openedDramaID,
                    client: client,
                    draft: draft,
                    onBack: { self.openedDramaID = nil },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenTryOn: onOpenTryOn,
                    onOpenOrders: onOpenOrders,
                    onOpenProfile: onOpenProfile
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: openedDramaID)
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
                onOpenTryOn()
            },
            onOpenOrders: {
                showReservationCart = false
                onOpenOrders()
            },
            onOpenProfile: {
                showReservationCart = false
                onOpenProfile()
            }
        )
        .loginCover(pending: $pendingLogin, client: client)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("热门古装剧"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L("找到你喜欢的剧中风格"))
                .font(Theme.songti(26))
                .tracking(2)
                .foregroundStyle(Theme.title)
                .padding(.top, 4)
            Text(L("按剧集看风格相似的造型。"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var searchRow: some View {
        HStack(spacing: 8) {
            TextField(
                "",
                text: $query,
                prompt: Text(L("搜索剧名"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.whisper)
            )
            .font(Theme.pingfang(13))
            .foregroundStyle(Theme.body)
            .focused($searchFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit {
                searchFocused = false
                Task { await apply(query) }
            }

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(Theme.hint)
                        .frame(width: 28, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("清除"))
            }

            Button {
                searchFocused = false
                Task { await apply(query) }
            } label: {
                Text(L("搜索"))
                    .font(Theme.pingfang(12))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 36)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)
        }
    }

    @ViewBuilder
    private var listBody: some View {
        if displayed != nil {
            if catalog?.isEmpty == true {
                statusText(L("暂时没有可展示的剧集"))
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        if missed {
                            Text(L("没有找到这部剧"))
                                .font(Theme.pingfang(14))
                                .foregroundStyle(Theme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, Theme.pageInset)
                                .padding(.top, 16)
                                .padding(.bottom, 4)
                        }
                        if let displayed {
                            ForEach(displayed) { drama in
                                dramaRow(drama)
                            }
                        }
                        if displayed?.isEmpty == false {
                            notice
                        }
                    }
                    .padding(.top, missed ? 0 : 4)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if loadFailed {
            statusText(L("剧集暂时没有加载出来"))
        } else {
            placeholders
        }
    }

    private func dramaRow(_ drama: DramaSeries) -> some View {
        Button {
            openedDramaID = drama.id
        } label: {
            HStack(alignment: .center, spacing: 14) {
                DramaPhoto(
                    imageName: drama.imageName,
                    focusX: drama.imageFocusX,
                    focusY: drama.imageFocusY,
                    width: 78,
                    height: 104,
                    fallback: drama.name
                )
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(drama.number)\u{3000}\(drama.genre)")
                        .font(Theme.pingfang(11))
                        .tracking(1)
                        .foregroundStyle(Theme.hint)
                    Text(L(drama.name))
                        .font(Theme.songti(18))
                        .tracking(1)
                        .foregroundStyle(Theme.title)
                        .padding(.top, 3)
                    Text(Lf("%@ 套相似造型", String(describing: drama.similarCount)))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L("查看"))
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(DramaPressStyle())
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.horizontal, Theme.pageInset)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(L("查看这部剧"))
    }

    private var notice: some View {
        Text(L("以下为风格相似的造型，图片为本店自有拍摄"))
            .font(Theme.pingfang(11))
            .foregroundStyle(Theme.whisper)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 14)
            .padding(.bottom, 16)
    }

    private func statusText(_ text: String) -> some View {
        Text(L(text))
            .font(Theme.pingfang(14))
            .foregroundStyle(Theme.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 24)
    }

    private var placeholders: some View {
        VStack(spacing: 12) {
            ForEach(0 ..< 3, id: \.self) { _ in
                HStack(alignment: .center, spacing: 14) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(width: 78, height: 104)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.placeholder)
                            .frame(width: 72, height: 12)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.placeholder)
                            .frame(width: 128, height: 18)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.placeholder)
                            .frame(width: 96, height: 12)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Theme.pageInset)
            }
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityLabel(L("正在加载剧集"))
    }

    private func apply(_ raw: String) async {
        searchGeneration += 1
        let generation = searchGeneration
        let keyword = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if keyword.isEmpty {
                let loaded = try await client.fetchDramas(nameKeyword: nil)
                guard generation == searchGeneration else { return }
                catalog = loaded
                displayed = loaded
                missed = false
                loadFailed = false
                return
            }
            let found = try await client.fetchDramas(nameKeyword: keyword)
            guard generation == searchGeneration else { return }
            if found.isEmpty {
                if catalog == nil {
                    catalog = try await client.fetchDramas(nameKeyword: nil)
                }
                guard generation == searchGeneration else { return }
                missed = true
                displayed = catalog
            } else {
                missed = false
                displayed = found
            }
            loadFailed = false
        } catch {
            guard generation == searchGeneration else { return }
            if catalog == nil {
                displayed = nil
                loadFailed = true
            }
        }
    }
}

/// 剧集同款和剧集详情共用的顶栏。预约单打开预约单页，数字跟已加入的项目数量一致。
struct DramaTopBar: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let draft: ReservationDraft
    var onBack: () -> Void
    var onOpenCart: () -> Void

    var body: some View {
        let _ = languageRuntime.revision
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

                Button(action: onOpenCart) {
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
}

/// 这一页的底部五项。按设计图，没有当前项。
struct DramaBottomBar: View {
    @Environment(\.languageRuntime) private var languageRuntime
    @Binding var pendingLogin: PendingLogin?
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @Environment(\.guestSession) private var session

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(DramaTab.allCases) { tab in
                    Button {
                        switch tab {
                        case .runway:
                            onGoHome()
                        case .packages:
                            onOpenPackages()
                        case .tryOn:
                            onOpenTryOn()
                        case .orders:
                            LoginGate.enter(session: session, pending: $pendingLogin) {
                                onOpenOrders()
                            }
                        case .profile:
                            onOpenProfile()
                        }
                    } label: {
                        Text(L(tab.rawValue))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.hint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L(hint(tab)))
                }
            }
            .padding(.horizontal, 8)
        }
        .background(Theme.background)
    }

    private func hint(_ tab: DramaTab) -> String {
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
            return L("打开我的")
        }
    }
}

private enum DramaTab: String, CaseIterable, Identifiable {
    case runway = "走秀"
    case packages = "套餐"
    case tryOn = "试妆"
    case orders = "订单"
    case profile = "我的"

    var id: String { rawValue }
}

/// 竖图按设计图的 object-position 裁进相框。水平、竖直都按这个百分比对齐。
struct DramaPhoto: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let imageName: String
    let focusX: Double
    let focusY: Double
    let width: CGFloat
    let height: CGFloat
    var fallback: String = ""

    var body: some View {
        let _ = languageRuntime.revision
        Group {
            if let image = UIImage(named: imageName), image.size.width > 0, image.size.height > 0 {
                framed(image)
            } else {
                ZStack {
                    Theme.placeholder
                    Text(L(fallback))
                        .font(Theme.pingfang(11))
                        .foregroundStyle(Theme.hint)
                        .multilineTextAlignment(.center)
                        .padding(4)
                }
                .frame(width: width, height: height)
            }
        }
        .accessibilityHidden(true)
    }

    private func framed(_ image: UIImage) -> some View {
        let scale = max(width / image.size.width, height / image.size.height)
        let scaledWidth = image.size.width * scale
        let scaledHeight = image.size.height * scale
        let offsetX = (width - scaledWidth) * (CGFloat(focusX) - 0.5)
        let offsetY = (height - scaledHeight) * (CGFloat(focusY) - 0.5)
        return Color.clear
            .frame(width: width, height: height)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: scaledWidth, height: scaledHeight)
                    .offset(x: offsetX, y: offsetY)
            }
            .clipped()
            .background(Theme.placeholder)
    }
}

struct DramaPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.45 : 1)
    }
}

#Preview {
    DramaLooksView(
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onGoHome: {},
        onOpenPackages: {},
        onOpenTryOn: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}
