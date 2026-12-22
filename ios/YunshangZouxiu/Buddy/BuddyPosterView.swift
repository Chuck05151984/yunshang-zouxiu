import Photos
import SwiftUI
import UIKit

/// 用系统自带的画面渲染生成竖版招募海报，不引入第三方库。
enum BuddyPosterRenderer {
    @MainActor
    static func render(detail: BuddyGroupDetail) -> UIImage? {
        let canvas = BuddyPosterCanvas(detail: detail)
            .frame(width: 360, height: 640)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 3
        return renderer.uiImage
    }
}

struct PresentedBuddyPoster: Identifiable {
    let id = UUID()
    let detail: BuddyGroupDetail
    let image: UIImage
}

/// 海报预览。保存、分享、复制文案都在这一层完成。
struct BuddyPosterPreview: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let presented: PresentedBuddyPoster
    var onClose: () -> Void

    @State private var notice: String?

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            HStack {
                Button(L("关闭"), action: onClose)
                    .font(Theme.pingfang(15))
                    .foregroundStyle(Theme.body)
                Spacer()
                Text(L("招募海报"))
                    .font(Theme.songti(18))
                    .foregroundStyle(Theme.title)
                Spacer()
                Color.clear.frame(width: 44, height: 20)
            }
            .padding(.horizontal, Theme.pageInset)
            .frame(height: 48)

            ScrollView {
                Image(uiImage: presented.image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 28)
                    .padding(.top, 8)
                    .accessibilityLabel(L("招募海报预览"))
            }
            .scrollIndicators(.hidden)

            if let notice {
                Text(L(notice))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Theme.pageInset)
                    .padding(.bottom, 8)
            }

            VStack(spacing: 10) {
                posterButton(L("保存海报到相册"), filled: true) {
                    Task { await savePoster() }
                }
                posterButton(L("分享到微信或小红书"), filled: false) {
                    sharePoster()
                }
                posterButton(L("复制招募文案"), filled: false) {
                    copyCopywriting()
                }
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
    }

    private func posterButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L(title))
                .font(Theme.pingfang(16))
                .foregroundStyle(filled ? Color.white : Theme.title)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Capsule().fill(filled ? Theme.buttonBlack : Theme.background))
                .overlay {
                    if !filled {
                        Capsule().stroke(Theme.buttonBlack, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func savePoster() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            notice = L("需要允许访问相册。可以在手机设置中开启权限。")
            return
        }
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: presented.image)
                } completionHandler: { saved, error in
                    if saved {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: error ?? TravelAPIError.unavailable)
                    }
                }
            }
            notice = L("已保存到相册")
        } catch {
            notice = L("暂时无法保存海报")
        }
    }

    private func sharePoster() {
        guard let presenter = topViewController() else {
            notice = L("暂时无法分享")
            return
        }
        let controller = UIActivityViewController(
            activityItems: [presented.image, presented.detail.shareCopy],
            applicationActivities: nil
        )
        presenter.present(controller, animated: true)
    }

    private func copyCopywriting() {
        UIPasteboard.general.string = presented.detail.shareCopy
        notice = L("已复制文案，去小红书/微信粘贴即可")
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

/// 国风竖版海报画面。标题、造型、日期场次、景点、拼拍价、剩余名额、团号和搭子要求都画在这一张上。
struct BuddyPosterCanvas: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let detail: BuddyGroupDetail

    var body: some View {
        let _ = languageRuntime.revision
        let card = detail.card
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.97, green: 0.94, blue: 0.90),
                    Color(red: 0.93, green: 0.88, blue: 0.82)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Theme.accent)
                        .frame(width: 22, height: 22)
                        .overlay {
                            Text(L("云"))
                                .font(Theme.songti(12))
                                .foregroundStyle(Color.white)
                        }
                    Text(L("云裳走秀 · 横店约拍找搭子"))
                        .font(Theme.songti(16))
                        .foregroundStyle(Theme.title)
                    Spacer()
                }
                .padding(.bottom, 14)

                posterImage
                    .frame(height: 250)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                Text(L(card.displayLookName))
                    .font(Theme.songti(28))
                    .foregroundStyle(Theme.title)
                    .padding(.top, 16)
                Text("\(card.shootDateLabel)  \(card.displaySessionLabel)")
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 8)
                Text(L(card.scenicSpot))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 4)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(PriceFormat.yuan(card.buddyPrice))
                        .font(Theme.songti(26))
                        .foregroundStyle(Theme.accent)
                    Text(Lf("每人立省 %@", String(describing: PriceFormat.yuan(card.savings))))
                        .font(Theme.pingfang(13))
                        .foregroundStyle(Theme.body)
                }
                .padding(.top, 12)

                Text(L(card.remainLabel))
                    .font(Theme.pingfang(14))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.accent))
                    .padding(.top, 12)

                Text(Lf("团号 %@", String(describing: card.groupNo)))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .padding(.top, 12)

                if !card.requirements.isEmpty {
                    Text(Lf("搭子要求：%@", String(describing: card.requirements)))
                        .font(Theme.pingfang(12))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(3)
                        .padding(.top, 8)
                }

                Spacer(minLength: 8)
                Text(L("妆造工作室集合 · 专车接驳"))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
            }
            .padding(22)
        }
    }

    private var posterImage: some View {
        ZStack {
            Theme.placeholder
            if UIImage(named: detail.displayImageName) != nil {
                Image(detail.displayImageName)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(L(detail.card.displayLookName))
                    .font(Theme.songti(22))
                    .foregroundStyle(Theme.hint)
            }
        }
    }
}
