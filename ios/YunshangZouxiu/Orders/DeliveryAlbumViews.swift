import AVKit
import Photos
import SwiftUI
import UIKit

/// 成片交付相册。按原片、精修图、走秀短视频分类。
struct DeliveryAlbumSection: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let album: TravelDeliveryAlbum
    let phone: String

    @State private var preview: DeliveryPreview?

    var body: some View {
        let _ = languageRuntime.revision
        VStack(alignment: .leading, spacing: 16) {
            Text(L("成片交付相册"))
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
            if album.isEmpty {
                Text(L("成片还在制作中，交付后会出现在这里。"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.hint)
            } else {
                albumGroup(title: L("原片底片"), items: album.original)
                albumGroup(title: L("精修图"), items: album.retouched)
                albumGroup(title: L("走秀短视频"), items: album.video)
            }
        }
        .fullScreenCover(item: $preview) { item in
            DeliveryPreviewCover(preview: item, phone: phone, onClose: { preview = nil })
        }
    }

    @ViewBuilder
    private func albumGroup(title: String, items: [TravelDeliveryItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(L(title))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(items) { item in
                        Button {
                            preview = DeliveryPreview(item: item)
                        } label: {
                            DeliveryThumb(item: item, phone: phone)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct DeliveryPreview: Identifiable {
    let item: TravelDeliveryItem
    var id: String { item.id }
}

private struct DeliveryThumb: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let item: TravelDeliveryItem
    let phone: String
    @State private var image: UIImage?

    var body: some View {
        let _ = languageRuntime.revision
        ZStack {
            Theme.placeholder
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if item.isVideo {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.title)
            } else {
                Text(L(item.title.isEmpty ? "成片" : item.title))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(8)
            }
            if item.isVideo {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Image(systemName: "play.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white)
                            .padding(6)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .padding(8)
                    }
                }
            }
        }
        .frame(height: 120)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task {
            await loadThumb()
        }
        .accessibilityLabel(L(item.title.isEmpty ? item.categoryLabel : item.title))
    }

    private func loadThumb() async {
        guard !item.isVideo else { return }
        do {
            let (data, _) = try await TravelAPIClient.shared.downloadMedia(for: item, phone: phone)
            image = UIImage(data: data)
        } catch {
            image = nil
        }
    }
}

private struct DeliveryPreviewCover: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let preview: DeliveryPreview
    let phone: String
    var onClose: () -> Void

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var notice: String?
    @State private var isSaving = false

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            HStack {
                Button(L("关闭"), action: onClose)
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Spacer()
                Button(isSaving ? L("正在保存") : L("保存到相册")) {
                    Task { await save() }
                }
                .font(Theme.pingfang(16))
                .foregroundStyle(Theme.title)
                .disabled(isSaving)
            }
            .padding(.horizontal, Theme.pageInset)
            .frame(height: 48)

            if preview.item.isVideo {
                if let player {
                    VideoPlayer(player: player)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onAppear { player.play() }
                } else {
                    ProgressView(L("正在打开短视频"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
            } else {
                ProgressView(L("正在打开成片"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let notice {
                Text(L(notice))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .padding(.bottom, 16)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .task {
            await load()
        }
        .onDisappear {
            player?.pause()
        }
    }

    private func load() async {
        do {
            if preview.item.isVideo {
                guard let url = await TravelAPIClient.shared.mediaURL(for: preview.item, phone: phone) else {
                    notice = L("暂时无法打开这份成片")
                    return
                }
                player = AVPlayer(url: url)
            } else {
                let (data, _) = try await TravelAPIClient.shared.downloadMedia(for: preview.item, phone: phone)
                image = UIImage(data: data)
                if image == nil {
                    notice = L("暂时无法打开这份成片")
                }
            }
        } catch {
            notice = L("暂时无法打开这份成片")
        }
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            notice = L("需要允许访问相册。可以在手机设置中开启权限。")
            return
        }
        do {
            if preview.item.isVideo {
                let (data, url) = try await TravelAPIClient.shared.downloadMedia(for: preview.item, phone: phone)
                let ext = url.pathExtension.isEmpty ? "mp4" : url.pathExtension
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("yunshang-\(preview.item.id).\(ext)")
                try data.write(to: file, options: .atomic)
                try await saveVideo(file)
            } else if let image {
                try await saveImage(image)
            } else {
                let (data, _) = try await TravelAPIClient.shared.downloadMedia(for: preview.item, phone: phone)
                guard let image = UIImage(data: data) else {
                    notice = L("暂时无法保存")
                    return
                }
                try await saveImage(image)
            }
            notice = L("已保存到相册")
        } catch {
            notice = L("暂时无法保存")
        }
    }

    private func saveImage(_ image: UIImage) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { saved, error in
                if saved {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: error ?? TravelAPIError.unavailable)
                }
            }
        }
    }

    private func saveVideo(_ file: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file)
            } completionHandler: { saved, error in
                if saved {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: error ?? TravelAPIError.unavailable)
                }
            }
        }
    }
}
