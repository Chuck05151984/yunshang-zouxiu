import Foundation
import Observation

/// 首页连续走秀的播放。画面停住、放慢、上一套下一套，都在这里。
@MainActor
@Observable
final class RunwayPlaybackModel {
    enum Phase {
        case loading
        case playing
        case transitioning
        case empty
        case failed
    }

    /// 每套停留 3 到 4 秒，取中间。
    static let dwellDuration: TimeInterval = 3.5
    /// 切换过程约 1 秒。
    static let transitionDuration: TimeInterval = 1
    /// 规范只说按住放慢，没有写放慢到多少。这里按正常速度的三分之一。
    static let slowScale = 1.0 / 3.0

    private let client: GuestDataAccessing
    private var loadToken = 0
    private var didStart = false
    private var lastTick: Date?
    private var dwellElapsed: TimeInterval = 0
    private var transitionElapsed: TimeInterval = 0

    private(set) var phase: Phase = .loading
    private(set) var looks: [RunwayLook] = []
    private(set) var index = 0
    private(set) var outgoingIndex: Int?
    private(set) var isPaused = false
    private(set) var isSlow = false
    private(set) var selectedCategory: RunwayCategory = .all
    private(set) var isHoldingForLookList = false

    var reduceMotion = false
    let reservationBadgeCount: Int

    init(client: GuestDataAccessing) {
        self.client = client
        reservationBadgeCount = client.sampleReservationBadgeCount
    }

    var hasLooks: Bool {
        !looks.isEmpty && (phase == .playing || phase == .transitioning)
    }

    var currentLook: RunwayLook? {
        looks.indices.contains(index) ? looks[index] : nil
    }

    var outgoingLook: RunwayLook? {
        guard phase == .transitioning, let outgoingIndex, looks.indices.contains(outgoingIndex) else {
            return nil
        }
        return looks[outgoingIndex]
    }

    /// 0 是切换刚开始，1 是切换结束。减少动态效果时不走这段。
    var slideProgress: Double {
        guard phase == .transitioning else { return 1 }
        let raw = min(1, transitionElapsed / Self.transitionDuration)
        return raw * raw * (3 - 2 * raw)
    }

    var showsPlayIcon: Bool {
        isPaused
    }

    /// 进度按当前分类里的顺序，从 1 开始，例如「02 / 06」。
    var progressLabel: String {
        guard !looks.isEmpty else { return "00 / 00" }
        return String(format: "%02d / %02d", index + 1, looks.count)
    }

    var statusMessage: String {
        if phase == .failed || selectedCategory == .all {
            return "暂时没有可展示的造型"
        }
        return "这个分类暂时没有造型"
    }

    /// 只在第一次进入首页时拉数据。弹出造型清单时如果任务被重新跑，不要把走秀跳回第一套。
    func start() async {
        guard !didStart else { return }
        didStart = true
        await reload()
    }

    func reload() async {
        loadToken += 1
        let token = loadToken
        let category = selectedCategory
        do {
            let result = try await client.fetchHomeRunwayLooks(category: category.requestCategory)
            guard token == loadToken else { return }
            looks = result
            index = 0
            outgoingIndex = nil
            dwellElapsed = 0
            transitionElapsed = 0
            isPaused = false
            phase = result.isEmpty ? .empty : .playing
        } catch {
            guard token == loadToken else { return }
            looks = []
            outgoingIndex = nil
            phase = .failed
        }
    }

    func select(_ category: RunwayCategory) {
        guard category != selectedCategory else { return }
        selectedCategory = category
        Task { await reload() }
    }

    func tick(to date: Date) {
        let previous = lastTick
        lastTick = date
        guard let previous, !isPaused else { return }
        guard phase == .playing || phase == .transitioning else { return }

        let raw = min(0.1, date.timeIntervalSince(previous))
        let dt = raw * (isSlow ? Self.slowScale : 1)

        if phase == .playing {
            guard looks.count > 1 else { return }
            dwellElapsed += dt
            if dwellElapsed >= Self.dwellDuration {
                beginTransition(to: (index + 1) % looks.count)
            }
        } else {
            transitionElapsed += dt
            if transitionElapsed >= Self.transitionDuration {
                finishTransition()
            }
        }
    }

    func setSlow(_ slow: Bool) {
        isSlow = slow
    }

    func togglePause() {
        guard hasLooks else { return }
        isPaused.toggle()
    }

    /// 手动切换后继续自动播放。delta 为 1 是下一套，-1 是上一套，到头会绕回去。
    func go(by delta: Int) {
        guard looks.count > 1, hasLooks || phase == .playing || phase == .transitioning else { return }
        let next = (index + delta + looks.count) % looks.count
        isPaused = false
        beginTransition(to: next)
    }

    /// 点击模特或「查看这套」：停在当前这一套。若正在切换，定格到已经显示信息的那一套。
    func freezeForLookList() {
        guard currentLook != nil else { return }
        if phase == .transitioning {
            finishTransition()
        }
        isPaused = true
        isHoldingForLookList = true
    }

    /// 造型清单关掉之后，从当前这一套继续播放。
    func resumeAfterClosingLookList() {
        guard isHoldingForLookList else { return }
        isHoldingForLookList = false
        isPaused = false
        dwellElapsed = 0
    }

    func updateReduceMotion(_ enabled: Bool) {
        reduceMotion = enabled
        if enabled, phase == .transitioning {
            finishTransition()
        }
    }

    private func beginTransition(to newIndex: Int) {
        guard looks.indices.contains(newIndex) else { return }
        if reduceMotion || looks.count < 2 {
            index = newIndex
            outgoingIndex = nil
            transitionElapsed = 0
            dwellElapsed = 0
            phase = .playing
            return
        }
        if phase != .transitioning, newIndex == index { return }
        outgoingIndex = index
        index = newIndex
        transitionElapsed = 0
        dwellElapsed = 0
        phase = .transitioning
    }

    private func finishTransition() {
        outgoingIndex = nil
        transitionElapsed = 0
        dwellElapsed = 0
        phase = .playing
    }
}
