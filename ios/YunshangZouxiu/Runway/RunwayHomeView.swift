import SwiftUI
import UIKit

/// 首页（走秀）。打开应用后的第一页，浏览不需要登录。
/// 设计稿底部是分类和播放控制，没有五项底部导航。风格规范也写底部导航用于首页以外的页面。
/// 首页要不要显示底部导航，文档没写死，所以这一版按设计稿来，不另外做标签页。
struct RunwayHomeView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    private let client: GuestDataAccessing
    @State private var model: RunwayPlaybackModel
    @State private var draft = ReservationDraft()
    @State private var showMenu = false
    @State private var showPackages = false
    @State private var showBuddyPlaza = false
    @State private var showCeremonies = false
    @State private var showPlaces = false
    @State private var showDramas = false
    @State private var showTryOn = false
    @State private var showOrders = false
    @State private var showProfile = false
    @State private var showReservationCart = false
    /// 造型清单只由这一套造型打开。再配一个布尔开关时，系统会先把弹层画出来，第一次点开是空白页。
    @State private var listedLook: RunwayLook?
    @State private var pressWatch = PressWatch()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?

    init(client: GuestDataAccessing = SampleGuestDataAccess()) {
        self.client = client
        _model = State(initialValue: RunwayPlaybackModel(client: client))
    }

    var body: some View {
        let _ = languageRuntime.revision
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
            screen
                .onChange(of: timeline.date) { _, date in
                    model.tick(to: date)
                }
        }
        .background(Theme.background)
        .preferredColorScheme(.light)
        .task {
            model.updateReduceMotion(reduceMotion)
            await model.start()
        }
        .onChange(of: reduceMotion) { _, enabled in
            model.updateReduceMotion(enabled)
        }
        .onDisappear {
            pressWatch.task?.cancel()
            pressWatch.task = nil
        }
        .sheet(item: $listedLook, onDismiss: {
            model.resumeAfterClosingLookList()
        }) { look in
            LookListSheet(
                look: look,
                client: client,
                draft: draft,
                onOpenPackages: {
                    listedLook = nil
                    showPackages = true
                }
            )
        }
        .overlay {
            if showPackages {
                PackageListView(client: client, draft: draft, onBack: {
                    showPackages = false
                })
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showPackages)
        .overlay {
            if showBuddyPlaza {
                BuddyPlazaView(
                    client: client,
                    draft: draft,
                    onBack: { showBuddyPlaza = false }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showBuddyPlaza)
        .overlay {
            if showCeremonies {
                CeremonyZoneView(
                    client: client,
                    draft: draft,
                    onGoHome: { showCeremonies = false },
                    onOpenPackages: {
                        showCeremonies = false
                        showPackages = true
                    },
                    onOpenTryOn: {
                        showCeremonies = false
                        showTryOn = true
                    },
                    onOpenOrders: {
                        showCeremonies = false
                        showOrders = true
                    },
                    onOpenProfile: {
                        showCeremonies = false
                        showProfile = true
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showCeremonies)
        .overlay {
            if showPlaces {
                PartnerPlacesView(
                    client: client,
                    draft: draft,
                    onGoHome: { showPlaces = false },
                    onOpenPackages: {
                        showPlaces = false
                        showPackages = true
                    },
                    onOpenTryOn: {
                        showPlaces = false
                        showTryOn = true
                    },
                    onOpenOrders: {
                        showPlaces = false
                        showOrders = true
                    },
                    onOpenProfile: {
                        showPlaces = false
                        showProfile = true
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showPlaces)
        .overlay {
            if showDramas {
                DramaLooksView(
                    client: client,
                    draft: draft,
                    onGoHome: { showDramas = false },
                    onOpenPackages: {
                        showDramas = false
                        showPackages = true
                    },
                    onOpenTryOn: {
                        showDramas = false
                        showTryOn = true
                    },
                    onOpenOrders: {
                        showDramas = false
                        showOrders = true
                    },
                    onOpenProfile: {
                        showDramas = false
                        showProfile = true
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showDramas)
        .overlay {
            if showTryOn {
                TryOnView(
                    presetPackageID: nil,
                    client: client,
                    draft: draft,
                    onBack: { showTryOn = false },
                    onGoHome: { showTryOn = false },
                    onOpenPackages: {
                        showTryOn = false
                        showPackages = true
                    },
                    onOpenOrders: {
                        LoginGate.enter(session: session, pending: $pendingLogin) {
                            showTryOn = false
                            showOrders = true
                        }
                    },
                    onOpenProfile: {
                        showTryOn = false
                        showProfile = true
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showTryOn)
        .overlay {
            if showOrders {
                OrdersView(client: client, draft: draft, onGoHome: {
                    showOrders = false
                }, onOpenPackages: {
                    showOrders = false
                    showPackages = true
                }, onOpenProfile: {
                    showOrders = false
                    showProfile = true
                })
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showOrders)
        .overlay {
            if showProfile {
                ProfileView(client: client, draft: draft, onGoHome: {
                    showProfile = false
                }, onOpenPackages: {
                    showProfile = false
                    showPackages = true
                }, onOpenOrders: {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        showProfile = false
                        showOrders = true
                    }
                })
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showProfile)
        .reservationCart(
            isPresented: $showReservationCart,
            draft: draft,
            client: client,
            onGoHome: {
                showReservationCart = false
            },
            onOpenPackages: {
                showReservationCart = false
                showPackages = true
            },
            onOpenTryOn: {
                showReservationCart = false
                showTryOn = true
            },
            onOpenOrders: {
                showReservationCart = false
                showOrders = true
            },
            onOpenProfile: {
                showReservationCart = false
                showProfile = true
            }
        )
        .loginCover(pending: $pendingLogin, client: client)
    }

    private var screen: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            seasonLabel
                .padding(.top, 28)
            titleBlock
                .padding(.top, 14)
            buddyEntry
                .padding(.top, 12)
            runwayStage
                .layoutPriority(1)
                .padding(.top, 8)
            if let look = model.currentLook, model.hasLooks {
                lookInfo(look)
                    .padding(.top, 8)
                PrimaryCapsuleButton(title: L("查看这套"), showsPlus: true) {
                    openLookList()
                }
                .padding(.top, 16)
            }
            controls
                .padding(.top, 18)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .overlay {
            if showMenu {
                RunwayMenuOverlay(onClose: { showMenu = false }, onSelect: { destination in
                    switch destination {
                    case .packages:
                        showMenu = false
                        showPackages = true
                    case .buddyPlaza:
                        showMenu = false
                        showBuddyPlaza = true
                    case .ceremonies:
                        showMenu = false
                        showCeremonies = true
                    case .places:
                        showMenu = false
                        showPlaces = true
                    case .tryOn:
                        showMenu = false
                        showTryOn = true
                    case .orders:
                        LoginGate.enter(session: session, pending: $pendingLogin) {
                            showMenu = false
                            showOrders = true
                        }
                    case .profile:
                        showMenu = false
                        showProfile = true
                    case .dramaLooks:
                        showMenu = false
                        showDramas = true
                    }
                })
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showMenu)
    }

    private var topBar: some View {
        ZStack {
            Text(L("云裳走秀"))
                .font(Theme.songti(22))
                .tracking(3)
                .foregroundStyle(Theme.title)
            HStack(spacing: 0) {
                Button {
                    showMenu = true
                } label: {
                    Text(L("菜单"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.body)
                }
                .buttonStyle(.plain)

                LanguageToggleButton()
                    .padding(.leading, 10)

                Spacer()

                Button {
                    showReservationCart = true
                } label: {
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
        .frame(height: 44)
    }

    private var seasonLabel: some View {
        Text(L("2026 季"))
            .font(Theme.pingfang(11))
            .tracking(2.2)
            .foregroundStyle(Theme.hint)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: -4) {
            Text(L("从行走，"))
            Text(L("到衣橱。"))
        }
        .font(Theme.songti(34))
        .foregroundStyle(Theme.title)
    }

    private var buddyEntry: some View {
        Button {
            showBuddyPlaza = true
        } label: {
            HStack(spacing: 8) {
                Text(L("约拍搭子"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.title)
                Text(L("横店找同行"))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                Spacer()
                Text(L("去广场"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Theme.placeholder)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("约拍搭子"))
        .accessibilityHint(L("打开横店约拍搭子广场"))
    }

    private var hintText: some View {
        Text(L("按住放慢，点击定格，\n挑选这一套。"))
            .font(Theme.pingfang(13))
            .foregroundStyle(Theme.whisper)
            .lineSpacing(4)
            .allowsHitTesting(false)
    }

    private var runwayStage: some View {
        ZStack(alignment: .topLeading) {
            stageContent
            hintText
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, minHeight: 220, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(runwayGesture)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var stageContent: some View {
        switch model.phase {
        case .loading:
            Theme.placeholder
        case .empty, .failed:
            Text(L(model.statusMessage))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        case .playing, .transitioning:
            slidingLooks
        }
    }

    private var slidingLooks: some View {
        GeometryReader { geo in
            let progress = model.slideProgress
            ZStack {
                if let outgoing = model.outgoingLook {
                    LookPortrait(look: outgoing)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .offset(x: -geo.size.width * progress)
                        .accessibilityHidden(true)
                }
                if let current = model.currentLook {
                    LookPortrait(look: current)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .offset(x: model.phase == .transitioning ? geo.size.width * (1 - progress) : 0)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipped()
        .transaction { $0.disablesAnimations = true }
    }

    private func lookInfo(_ look: RunwayLook) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(look.number)
                .font(Theme.songti(26))
                .foregroundStyle(Theme.title)
            Text(L(look.name))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.body)
            Text(Lf("全套造型 %@ 项 · %@ 起", String(describing: look.itemCount), String(describing: PriceFormat.yuan(look.startingPrice))))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.secondary)
            if look.hasTravelInfo {
                if let minutes = look.durationMinutes {
                    Text(Lf("预计妆造 %@ 分钟", String(describing: minutes)))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                }
                if !look.recommendedSpots.isEmpty {
                    Text(Lf("横店推荐 %@", String(describing: look.recommendedSpots.joined(separator: "、"))))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                }
                if let solo = look.soloPrice {
                    let buddy = look.buddyPrice.map { Lf(" · 拼拍参考 %@", String(describing: PriceFormat.yuan($0))) } ?? ""
                    Text(Lf("单人参考 %@%@", String(describing: PriceFormat.yuan(solo)), String(describing: buddy)))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        HStack(alignment: .center, spacing: 4) {
            if model.hasLooks {
                progressMark
            }

            HStack(spacing: 0) {
                ForEach(RunwayCategory.allCases) { category in
                    filterButton(category)
                }
            }
            .lineLimit(1)

            Spacer(minLength: 0)

            if model.hasLooks {
                HStack(spacing: 4) {
                    transportButton(systemName: "chevron.left", label: L("上一个"), diameter: 26) {
                        model.go(by: -1)
                    }
                    transportButton(
                        systemName: model.showsPlayIcon ? "play" : "pause",
                        label: model.showsPlayIcon ? L("播放") : L("暂停"),
                        diameter: 30
                    ) {
                        model.togglePause()
                    }
                    transportButton(systemName: "chevron.right", label: L("下一个"), diameter: 26) {
                        model.go(by: 1)
                    }
                }
            }
        }
    }

    private var progressMark: some View {
        Text(model.progressLabel)
            .font(Theme.pingfang(12))
            .foregroundStyle(Theme.body)
            .monospacedDigit()
            .padding(.bottom, 5)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Theme.title)
                    .frame(height: 1.5)
            }
            .accessibilityLabel(Lf("第 %@ 套，共 %@ 套", String(describing: model.index + 1), String(describing: model.looks.count)))
    }

    private func filterButton(_ category: RunwayCategory) -> some View {
        let selected = model.selectedCategory == category
        return Button {
            model.select(category)
        } label: {
            Text(L(category.rawValue))
                .font(Theme.pingfang(12))
                .foregroundStyle(selected ? Color.white : Theme.hint)
                .lineLimit(1)
                .padding(.horizontal, selected ? 10 : 4)
                .padding(.vertical, 6)
                .background(selected ? Theme.buttonBlack : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : .isButton)
    }

    private func transportButton(
        systemName: String,
        label: String,
        diameter: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(Theme.body)
                .frame(width: diameter, height: diameter)
                .overlay {
                    Circle().stroke(Theme.line, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(label))
    }

    /// 按住约 0.2 秒后放慢。手指几乎没移动就松开，算点击定格。左右滑过一段，算上一套或下一套。
    private var runwayGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard pressWatch.task == nil else { return }
                pressWatch.task = Task {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    guard !Task.isCancelled else { return }
                    pressWatch.didSlow = true
                    model.setSlow(true)
                }
            }
            .onEnded { value in
                pressWatch.task?.cancel()
                pressWatch.task = nil
                let wasSlow = pressWatch.didSlow
                pressWatch.didSlow = false
                model.setSlow(false)

                let dx = value.translation.width
                let dy = value.translation.height
                if dx <= -48, abs(dx) > abs(dy) {
                    model.go(by: 1)
                } else if dx >= 48, abs(dx) > abs(dy) {
                    model.go(by: -1)
                } else if !wasSlow, abs(dx) < 18, abs(dy) < 18 {
                    openLookList()
                }
            }
    }

    private func openLookList() {
        guard let look = model.currentLook else { return }
        model.freezeForLookList()
        listedLook = look
    }
}

/// 放在 @State 里只为了保住同一个对象。改 task、didSlow 不会让界面重画，避免按下时把触摸弄断。
private final class PressWatch {
    var task: Task<Void, Never>?
    var didSlow = false
}

private struct LookPortrait: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let look: RunwayLook

    var body: some View {
        let _ = languageRuntime.revision
        Group {
            if UIImage(named: look.imageName) != nil {
                Image(look.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            } else {
                ZStack {
                    Theme.placeholder
                    Text(L(look.name))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.hint)
                }
            }
        }
        .accessibilityLabel(L(look.name))
    }
}

#Preview {
    RunwayHomeView()
}
