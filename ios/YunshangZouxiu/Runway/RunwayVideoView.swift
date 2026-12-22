import Observation
import Photos
import SwiftUI
import UIKit

/// 走秀视频。从试妆结果「看我走秀」进入，带上当前这次试妆效果。
/// 设计图没有底部导航。观看不用登录。第一版没有视频文件，用示例图走一段。
struct RunwayVideoView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let sample: RunwayVideoSample
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onReserve: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @Environment(\.guestSession) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback: RunwayVideoPlayback
    @State private var pendingLogin: PendingLogin?
    @State private var saveMessage: String?
    @State private var showReservationCart = false

    init(
        sample: RunwayVideoSample,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onReserve: @escaping () -> Void,
        onGoHome: @escaping () -> Void = {},
        onOpenPackages: @escaping () -> Void = {},
        onOpenTryOn: @escaping () -> Void = {},
        onOpenOrders: @escaping () -> Void = {},
        onOpenProfile: @escaping () -> Void = {}
    ) {
        self.sample = sample
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onReserve = onReserve
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenTryOn = onOpenTryOn
        self.onOpenOrders = onOpenOrders
        self.onOpenProfile = onOpenProfile
        _playback = State(initialValue: RunwayVideoPlayback(duration: sample.duration))
    }

    var body: some View {
        let _ = languageRuntime.revision
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !playback.showsPauseIcon)) { timeline in
            screen
                .onChange(of: timeline.date) { _, date in
                    playback.tick(to: date)
                }
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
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

    private var screen: some View {
        VStack(spacing: 0) {
            topBar
            ZStack(alignment: .topLeading) {
                runwayFigure
                titleBlock
                    .padding(.top, 15)
                    .padding(.horizontal, Theme.pageInset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            VStack(spacing: 0) {
                infoRow
                playRow
                    .padding(.top, 28)
                if let saveMessage {
                    Text(L(saveMessage))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                actions
                    .padding(.top, 12)
            }
            .layoutPriority(1)
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var lookName: String {
        sample.effect.title
    }

    private var lookMeta: String {
        let selection = sample.effect.selection
        return "\(selection.style.rawValue) · \(selection.makeup.rawValue) · \(selection.hair.rawValue)"
    }

    private var topBar: some View {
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
            .accessibilityHidden(true)

            HStack(spacing: 0) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(Theme.title)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("返回"))

                Spacer()

                Button {
                    showReservationCart = true
                } label: {
                    HStack(spacing: 6) {
                        Text(L("预约单"))
                            .font(Theme.pingfang(12))
                            .tracking(1)
                            .foregroundStyle(Theme.body)
                        Text("\(draft.count)")
                            .font(Theme.pingfang(10))
                            .foregroundStyle(Color.white)
                            .frame(minWidth: 16, minHeight: 16)
                            .padding(.horizontal, draft.count > 9 ? 4 : 0)
                            .background(Circle().fill(Theme.buttonBlack))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Lf("预约单 %@", String(describing: draft.count)))
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 46)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("走秀视频"))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L("看看你\n走上秀场。"))
                .font(Theme.songti(30))
                .foregroundStyle(Theme.title)
                .lineSpacing(2)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("用你的试妆效果，\n走一段给你看。"))
                .font(Theme.pingfang(11))
                .foregroundStyle(Theme.whisper)
                .lineSpacing(4)
                .padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 196, alignment: .leading)
        .allowsHitTesting(false)
    }

    private var runwayFigure: some View {
        GeometryReader { geo in
            let pose = stagePose(width: geo.size.width)
            figureImage
                .frame(maxWidth: geo.size.width * 0.86, maxHeight: min(420, geo.size.height))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .offset(x: pose.width, y: pose.height)
                .transaction { $0.disablesAnimations = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sample.isSample ? Lf("%@，示例效果", String(describing: lookName)) : lookName)
    }

    @ViewBuilder
    private var figureImage: some View {
        if UIImage(named: sample.imageName) != nil {
            Image(sample.imageName)
                .resizable()
                .scaledToFit()
        } else {
            Text(L(lookName))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.hint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.placeholder)
        }
    }

    /// 首页走秀是全身人像一路换。这里没有视频，就让这一张示例图按同样的步伐走完这一段。
    private func stagePose(width: CGFloat) -> CGSize {
        let rest = width * 0.08
        guard !reduceMotion else {
            return CGSize(width: rest, height: 0)
        }
        let travel = (0.5 - playback.elapsed / playback.duration) * 24
        let step = sin(playback.elapsed * .pi * 2 * 1.6)
        return CGSize(width: rest + travel + step * 8, height: -abs(step) * 5)
    }

    private var infoRow: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L(lookName))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.body)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L(lookMeta))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if sample.isSample {
                Text(L("示例效果"))
                    .font(Theme.pingfang(11))
                    .tracking(1)
                    .foregroundStyle(Theme.hint)
                    .padding(.bottom, 2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var playRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Text(playback.elapsedLabel)
                    .frame(width: 44, alignment: .leading)
                progressBar
                    .frame(maxWidth: .infinity)
                    .frame(height: 1)
                Text(playback.durationLabel)
                    .frame(width: 44, alignment: .trailing)
            }
            .font(Theme.pingfang(10))
            .tracking(1)
            .foregroundStyle(Theme.secondary)
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Lf("已播放 %@，共 %@", String(describing: playback.elapsedLabel), String(describing: playback.durationLabel)))
            pauseButton
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Theme.line)
                Rectangle()
                    .fill(Theme.buttonBlack)
                    .frame(width: max(0, geo.size.width * playback.progress))
            }
        }
    }

    private var pauseButton: some View {
        Button {
            playback.togglePlay()
        } label: {
            Image(systemName: playback.showsPauseIcon ? "pause" : "play")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(Theme.body)
                .frame(width: 34, height: 34)
                .overlay {
                    Circle().stroke(Theme.line, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(playback.showsPauseIcon ? "暂停" : L("播放")))
    }

    private var actions: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                outlineButton(L("保存")) {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        saveSample()
                    }
                }
                outlineButton(L("分享"), action: shareSample)
            }
            Button(action: onReserve) {
                Text(L("预约这套"))
                    .font(Theme.pingfang(15))
                    .tracking(2)
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("打开预约下单"))
        }
    }

    private func outlineButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L(title))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.title)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(Theme.background))
                .overlay {
                    Capsule().stroke(Theme.buttonBlack, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    /// 登录后写入当前账号的「我的走秀」，并尽量存进相册。没有视频文件时存的是这张示例图。
    private func saveSample() {
        let item = SavedRunway(
            id: sample.effect.id,
            title: lookName,
            subtitle: sample.isSample ? L("示例效果") : lookMeta,
            imageName: sample.imageName,
            cropX: 0.50,
            cropY: 0.30
        )
        Task { @MainActor in
            do {
                try await client.saveRunway(item)
            } catch {
                saveMessage = L("请先登录后再保存走秀")
                return
            }
            guard let image = UIImage(named: sample.imageName) else {
                saveMessage = L("已记入我的走秀")
                return
            }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                saveMessage = L("已记入我的走秀。需要允许访问相册才能同时存进相册。")
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { saved, _ in
                Task { @MainActor in
                    saveMessage = saved ? L("已保存到相册，并记入我的走秀") : L("已记入我的走秀，但相册没有保存成功")
                }
            }
        }
    }

    /// 分享要不要登录，文档没写明，所以这里不要求登录。
    private func shareSample() {
        var lines = [lookName, lookMeta]
        if sample.isSample {
            lines.append(L("示例效果"))
        }
        var items: [Any] = [lines.joined(separator: "\n")]
        if let image = UIImage(named: sample.imageName) {
            items.insert(image, at: 0)
        }
        guard let presenter = topViewController() else {
            saveMessage = L("暂时无法分享")
            return
        }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        presenter.present(controller, animated: true)
    }

    private func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

/// 设计图上的 8 秒进度。暂停时停住，再点从停住的地方继续。走到结尾再点，从头播放。
@MainActor
@Observable
private final class RunwayVideoPlayback {
    let duration: TimeInterval
    private(set) var elapsed: TimeInterval = 0
    private(set) var isPaused = false
    private var lastTick: Date?

    init(duration: TimeInterval) {
        self.duration = max(duration, 0.1)
    }

    var isFinished: Bool {
        elapsed >= duration - 0.001
    }

    var progress: Double {
        min(1, elapsed / duration)
    }

    /// 正在走的时候按钮画暂停。停住或走完时画播放。
    var showsPauseIcon: Bool {
        !isPaused && !isFinished
    }

    var elapsedLabel: String {
        Self.clock(elapsed)
    }

    var durationLabel: String {
        Self.clock(duration)
    }

    func tick(to date: Date) {
        let previous = lastTick
        lastTick = date
        guard let previous, !isPaused, !isFinished else { return }
        let dt = min(0.1, date.timeIntervalSince(previous))
        elapsed = min(duration, elapsed + dt)
    }

    func togglePlay() {
        if isFinished {
            elapsed = 0
            isPaused = false
            lastTick = nil
            return
        }
        isPaused.toggle()
        lastTick = nil
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let whole = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", whole / 60, whole % 60)
    }
}

#Preview(L("全套旅拍")) {
    RunwayVideoView(
        sample: SampleData.makeRunwayVideo(
            effect: SampleData.makeTryOnEffect(
                selection: TryOnSelection(
                    style: .ming,
                    makeup: .elegant,
                    hair: .updo,
                    packageID: SampleData.tryOnDefaultPackageID
                )
            )
        ),
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onReserve: {}
    )
}
