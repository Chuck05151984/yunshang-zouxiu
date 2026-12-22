import Photos
import SwiftUI
import UIKit

/// 试妆结果。没有单独的设计图，顶栏、字体、胶囊按钮和套餐详情、试妆页同一套。
/// 效果图是示例图。「看我走秀」打开走秀视频。「预约这套」打开预约下单。
struct TryOnResultView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let effects: [TryOnEffect]
    @Binding var focusID: String?
    let client: GuestDataAccessing
    var onBack: () -> Void
    var onChangeLook: () -> Void
    var onDeletePhoto: () -> Void
    var onWatchRunway: (RunwayVideoSample) -> Void
    var onReserve: (TryOnEffect) -> Void

    @Environment(\.guestSession) private var session
    @State private var pendingLogin: PendingLogin?
    @State private var saveMessage: String?
    @State private var isStartingRunway = false

    private var current: TryOnEffect? {
        if let focusID, let matched = effects.first(where: { $0.id == focusID }) {
            return matched
        }
        return effects.last
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            if let current {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        effectImage(current)
                        Text(L("示例效果"))
                            .font(Theme.pingfang(12))
                            .foregroundStyle(Theme.hint)
                            .padding(.top, 12)
                        Text(L(current.title))
                            .font(Theme.songti(28))
                            .foregroundStyle(Theme.title)
                            .padding(.top, 8)
                        if let subtitle = current.subtitle {
                            Text(L(subtitle))
                                .font(Theme.pingfang(14))
                                .foregroundStyle(Theme.secondary)
                                .padding(.top, 6)
                        }
                        Text(L("造型清单"))
                            .font(Theme.pingfang(15))
                            .foregroundStyle(Theme.title)
                            .padding(.top, 22)
                        VStack(spacing: 0) {
                            ForEach(current.lines) { line in
                                lookLine(line)
                            }
                        }
                        .padding(.top, 4)
                        if !effects.isEmpty {
                            Text(L("对比"))
                                .font(Theme.pingfang(15))
                                .foregroundStyle(Theme.title)
                                .padding(.top, 22)
                            compareRow
                                .padding(.top, 12)
                        }
                        actions
                            .padding(.top, 22)
                        if let saveMessage {
                            Text(L(saveMessage))
                                .font(Theme.pingfang(13))
                                .foregroundStyle(Theme.body)
                                .padding(.top, 10)
                        }
                    }
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            } else {
                Text(L("暂时没有试妆效果"))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .onChange(of: focusID) { _, _ in
            saveMessage = nil
        }
        .loginCover(pending: $pendingLogin, client: client)
    }

    private var topBar: some View {
        ZStack {
            Text(L("试妆效果"))
                .font(Theme.pingfang(17))
                .fontWeight(.medium)
                .foregroundStyle(Theme.title)
            HStack {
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
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    private func effectImage(_ effect: TryOnEffect) -> some View {
        GeometryReader { geo in
            ZStack {
                Theme.placeholder
                if UIImage(named: effect.imageName) != nil {
                    Image(effect.imageName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .clipped()
                } else {
                    Text(L(effect.title))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.hint)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .frame(height: 420)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Lf("%@，示例效果", String(describing: effect.title)))
    }

    private func lookLine(_ line: TryOnLookLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(L(line.category))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.hint)
                .frame(width: 44, alignment: .leading)
            Text(L(line.name))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.title)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var compareRow: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(effects) { effect in
                    let selected = effect.id == current?.id
                    Button {
                        focusID = effect.id
                    } label: {
                        VStack(spacing: 6) {
                            compareImage(effect)
                                .frame(width: 72, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(selected ? Theme.buttonBlack : Theme.line, lineWidth: selected ? 2 : 1)
                                }
                            Text(L(effect.compareTitle))
                                .font(Theme.pingfang(11))
                                .foregroundStyle(Theme.title)
                                .lineLimit(1)
                            Text(L(effect.compareDetail))
                                .font(Theme.pingfang(11))
                                .foregroundStyle(Theme.hint)
                                .lineLimit(1)
                        }
                        .frame(width: 76)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(effect.compareTitle) \(effect.compareDetail)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func compareImage(_ effect: TryOnEffect) -> some View {
        if UIImage(named: effect.imageName) != nil {
            Image(effect.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: 72, height: 96, alignment: .top)
                .clipped()
                .background(Theme.placeholder)
        } else {
            Theme.placeholder
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                outlineButton(L("换个造型"), action: onChangeLook)
                outlineButton(L("看我走秀")) {
                    guard let effect = current else { return }
                    Task { await startRunway(effect) }
                }
                .accessibilityHint(L("打开走秀视频"))
            }
            Button {
                if let current {
                    onReserve(current)
                }
            } label: {
                Text(L("预约这套"))
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("打开预约下单"))
            HStack(spacing: 12) {
                outlineButton(L("保存效果图")) {
                    LoginGate.enter(session: session, pending: $pendingLogin) {
                        saveCurrentEffect()
                    }
                }
                outlineButton(L("删除我的照片"), action: onDeletePhoto)
            }
        }
    }

    private func outlineButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L(title))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(Theme.background))
                .overlay {
                    Capsule().stroke(Theme.buttonBlack, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    /// 先要一段走秀，再进入走秀视频。第一版要回来的是示例图。
    private func startRunway(_ effect: TryOnEffect) async {
        guard !isStartingRunway else { return }
        isStartingRunway = true
        defer { isStartingRunway = false }
        do {
            let sample = try await client.generateRunwayVideo(effect: effect)
            onWatchRunway(sample)
        } catch {
            saveMessage = L("走秀暂时没有生成")
        }
    }

    /// 没登录时先到登录页。登录后写入当前账号的「我的试妆」，并尽量存进相册。
    private func saveCurrentEffect() {
        guard let current else {
            saveMessage = L("暂时无法保存效果图")
            return
        }
        let item = SavedTryOn(
            id: current.id,
            title: current.title,
            imageName: current.imageName,
            cropX: 0.50,
            cropY: 0.18
        )
        Task { @MainActor in
            do {
                try await client.saveTryOn(item)
            } catch {
                saveMessage = L("请先登录后再保存试妆")
                return
            }
            guard let image = UIImage(named: current.imageName) else {
                saveMessage = L("已记入我的试妆")
                return
            }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                saveMessage = L("已记入我的试妆。需要允许访问相册才能同时存进相册。")
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { saved, _ in
                Task { @MainActor in
                    saveMessage = saved ? L("已保存到相册，并记入我的试妆") : L("已记入我的试妆，但相册没有保存成功")
                }
            }
        }
    }
}
