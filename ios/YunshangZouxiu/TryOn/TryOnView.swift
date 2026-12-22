import AVFoundation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 试妆页。布局按已确认的设计图：没有底部五项导航。
/// 右上角「我的试妆」打开保存过的试妆，返回回到这一页。
/// 没有照片时「生成试妆效果」是灰色，不能点。生成后进入结果页，效果图用示例图。
struct TryOnView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let presetPackageID: String?
    /// 从剧集详情进来、并且试妆里已有这一款时才传。不传仍是原来的明制。
    let presetStyle: HanfuStyle?
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @Environment(\.guestSession) private var session
    @State private var options: TryOnOptions?
    @State private var loadFailed = false
    @State private var selection: TryOnSelection?
    @State private var preview: UIImage?
    @State private var acceptedJPEG: Data?
    @State private var photoMessage: String?
    @State private var generateMessage: String?
    @State private var isCheckingPhoto = false
    @State private var isGenerating = false
    @State private var photoToken = 0
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showPrivacy = false
    @State private var effects: [TryOnEffect] = []
    @State private var showResult = false
    @State private var focusEffectID: String?
    @State private var generateTask: Task<Void, Never>?
    @State private var showBooking = false
    @State private var bookingSubject: BookingSubject?
    @State private var isOpeningBooking = false
    @State private var showRunway = false
    @State private var runwaySample: RunwayVideoSample?
    @State private var showMyTryOns = false

    init(
        presetPackageID: String?,
        presetStyle: HanfuStyle? = nil,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void = {},
        onOpenOrders: @escaping () -> Void = {},
        onOpenProfile: @escaping () -> Void = {}
    ) {
        self.presetPackageID = presetPackageID
        self.presetStyle = presetStyle
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenOrders = onOpenOrders
        self.onOpenProfile = onOpenProfile
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            topBar
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    headline
                    uploadCard
                        .padding(.top, 12)
                    usageRow
                        .padding(.top, 8)
                    optionsBlock
                        .padding(.top, 14)
                    generateButton
                        .padding(.top, 14)
                    if let generateMessage {
                        Text(L(generateMessage))
                            .font(Theme.pingfang(13))
                            .foregroundStyle(Theme.body)
                            .padding(.top, 10)
                    }
                }
                .padding(.horizontal, Theme.pageInset)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .task {
            await loadOptions()
        }
        .onChange(of: session.didDeleteAccount) { _, deleted in
            if deleted {
                discardUploadedTryOn()
            }
        }
        .sheet(isPresented: $showPrivacy) {
            TryOnPrivacySheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showCamera) {
            TryOnCameraPicker(
                onImage: { image in
                    showCamera = false
                    if let data = image.jpegData(compressionQuality: 0.86) {
                        Task { await acceptPhoto(data) }
                    } else {
                        photoMessage = TryOnPhotoResult.unclear.message
                        acceptedJPEG = nil
                    }
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                await loadPickedPhoto(item)
            }
        }
        .overlay {
            if showResult {
                TryOnResultView(
                    effects: effects,
                    focusID: $focusEffectID,
                    client: client,
                    onBack: { showResult = false },
                    onChangeLook: { showResult = false },
                    onDeletePhoto: deletePhoto,
                    onWatchRunway: { sample in
                        guard !showRunway else { return }
                        runwaySample = sample
                        showRunway = true
                    },
                    onReserve: { effect in
                        Task { await openBooking(effect) }
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showResult)
        .overlay {
            if showRunway, let runwaySample {
                RunwayVideoView(
                    sample: runwaySample,
                    client: client,
                    draft: draft,
                    onBack: { showRunway = false },
                    onReserve: {
                        Task { await openBooking(runwaySample.effect) }
                    },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages,
                    onOpenTryOn: {
                        showRunway = false
                        showResult = false
                    },
                    onOpenOrders: onOpenOrders,
                    onOpenProfile: onOpenProfile
                )
                .id(runwaySample.effect.id)
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showRunway)
        .overlay {
            if showBooking, let bookingSubject {
                BookingOrderView(
                    subject: bookingSubject,
                    client: client,
                    draft: draft,
                    onBack: { showBooking = false },
                    onGoHome: onGoHome,
                    onOpenPackages: {
                        showBooking = false
                        onOpenPackages()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showBooking)
        .overlay {
            if showMyTryOns {
                MyTryOnView(
                    client: client,
                    draft: draft,
                    onBack: { showMyTryOns = false },
                    onGoHome: {
                        showMyTryOns = false
                        onGoHome()
                    },
                    onOpenPackages: {
                        showMyTryOns = false
                        onOpenPackages()
                    },
                    onOpenTryOn: {
                        showMyTryOns = false
                    },
                    onOpenOrders: {
                        showMyTryOns = false
                        onOpenOrders()
                    },
                    onOpenProfile: {
                        showMyTryOns = false
                        onOpenProfile()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showMyTryOns)
    }

    private var canGenerate: Bool {
        acceptedJPEG != nil && selection != nil && !isCheckingPhoto && !isGenerating
    }

    /// 生成过程中按钮仍是黑色，只是不能再点。没照片时按设计图用灰色。
    private var generateLooksReady: Bool {
        acceptedJPEG != nil && selection != nil && !isCheckingPhoto
    }

    private var topBar: some View {
        ZStack {
            Text(L("试妆"))
                .font(Theme.pingfang(17))
                .fontWeight(.medium)
                .foregroundStyle(Theme.title)

            HStack(spacing: 0) {
                Button {
                    generateTask?.cancel()
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.title)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("返回"))

                Spacer()

                Button {
                    showMyTryOns = true
                } label: {
                    Text(L("我的试妆"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.hint)
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("打开我的试妆"))
            }
        }
        .padding(.horizontal, Theme.pageInset)
        .frame(height: 44)
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("上传照片 · 看看你穿上的样子"))
                .font(Theme.pingfang(13))
                .foregroundStyle(Theme.hint)
            Text(L("先看看，\n再决定穿哪一套。"))
                .font(Theme.songti(32))
                .foregroundStyle(Theme.title)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var uploadCard: some View {
        VStack(spacing: 10) {
            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 210)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(L("已上传的照片"))
            } else {
                ZStack {
                    Circle()
                        .stroke(Theme.secondary.opacity(0.28), lineWidth: 1)
                        .frame(width: 48, height: 48)
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(Theme.secondary)
                }
                .padding(.top, 4)
                Text(L("上传一张你的照片"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Theme.title)
                Text(L("请上传正面清晰的照片"))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.hint)
            }

            if let photoMessage {
                Text(L(photoMessage))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text(L(preview == nil ? "上传照片" : L("重新上传")))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 18)
                        .frame(height: 36)
                        .background(Capsule().fill(Theme.buttonBlack))
                }
                .buttonStyle(.plain)
                .disabled(isCheckingPhoto || isGenerating)
                .accessibilityHint(L(preview == nil ? "从相册选择照片" : L("更换已上传的照片")))

                Button(action: openCamera) {
                    Text(L("拍照"))
                        .font(Theme.pingfang(14))
                        .foregroundStyle(Theme.title)
                        .padding(.horizontal, 22)
                        .frame(height: 36)
                        .background(Capsule().fill(Theme.background))
                        .overlay {
                            Capsule().stroke(Theme.secondary.opacity(0.28), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isCheckingPhoto || isGenerating)
            }
            .padding(.bottom, 2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.placeholder)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.secondary.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
    }

    private var usageRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(L("照片仅用于生成试妆效果"))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
            Spacer(minLength: 8)
            Button {
                showPrivacy = true
            } label: {
                HStack(spacing: 2) {
                    Text(L("隐私说明"))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                }
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.hint)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var optionsBlock: some View {
        if let options, let selection {
            VStack(alignment: .leading, spacing: 0) {
                optionRow(title: L("汉服款式"), names: options.styles.map(\.rawValue), selected: selection.style.rawValue) { name in
                    guard let style = options.styles.first(where: { $0.rawValue == name }) else { return }
                    updateSelection { $0.style = style }
                }
                optionRow(title: L("妆容"), names: options.makeups.map(\.rawValue), selected: selection.makeup.rawValue) { name in
                    guard let makeup = options.makeups.first(where: { $0.rawValue == name }) else { return }
                    updateSelection { $0.makeup = makeup }
                }
                .padding(.top, 12)
                optionRow(title: L("发型"), names: options.hairs.map(\.rawValue), selected: selection.hair.rawValue) { name in
                    guard let hair = options.hairs.first(where: { $0.rawValue == name }) else { return }
                    updateSelection { $0.hair = hair }
                }
                .padding(.top, 12)

                Text(L("或直接选套餐造型"))
                    .font(Theme.pingfang(13))
                    .foregroundStyle(Theme.hint)
                    .padding(.top, 14)

                packageRow(options.packages, selection: selection)
                    .padding(.top, 8)
            }
        } else if loadFailed {
            Text(L("试妆选项暂时没有加载出来"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            optionPlaceholders
        }
    }

    private var optionPlaceholders: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(0 ..< 3, id: \.self) { _ in
                HStack(spacing: 8) {
                    ForEach(0 ..< 3, id: \.self) { _ in
                        Capsule()
                            .fill(Theme.placeholder)
                            .frame(width: 64, height: 34)
                    }
                }
            }
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.placeholder)
                .frame(height: 132)
        }
    }

    private func optionRow(
        title: String,
        names: [String],
        selected: String,
        onSelect: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L(title))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.title)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(names, id: \.self) { name in
                        chip(title: name, selected: name == selected) {
                            onSelect(name)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: 36)
        }
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L(title))
                .font(Theme.pingfang(14))
                .foregroundStyle(selected ? Color.white : Theme.title)
                .padding(.horizontal, 16)
                .frame(height: 34)
                .background(Capsule().fill(selected ? Theme.buttonBlack : Theme.background))
                .overlay {
                    if !selected {
                        Capsule().stroke(Theme.secondary.opacity(0.28), lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func packageRow(_ packages: [ExperiencePackage], selection: TryOnSelection) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(packages) { package in
                        packageCard(package, selected: selection.packageID == package.id)
                            .id(package.id)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .frame(height: 136)
            .task {
                guard let id = selection.packageID else { return }
                try? await Task.sleep(nanoseconds: 50_000_000)
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }

    private func packageCard(_ package: ExperiencePackage, selected: Bool) -> some View {
        Button {
            updateSelection { current in
                current.packageID = current.packageID == package.id ? nil : package.id
            }
        } label: {
            VStack(spacing: 6) {
                packageImage(package)
                    .frame(width: 78, height: 102)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(selected ? Theme.buttonBlack : Theme.line, lineWidth: selected ? 2 : 1)
                    }
                Text(L(package.name))
                    .font(Theme.pingfang(12))
                    .foregroundStyle(Theme.title)
                    .lineLimit(1)
            }
            .frame(width: 78)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(package.name))
        .accessibilityHint(L(selected ? "再点一次取消这套" : L("选中这套造型")))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func packageImage(_ package: ExperiencePackage) -> some View {
        if UIImage(named: package.imageName) != nil {
            Image(package.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: 78, height: 102, alignment: .top)
                .clipped()
                .background(Theme.placeholder)
        } else {
            ZStack {
                Theme.placeholder
                Text(L(package.name))
                    .font(Theme.pingfang(11))
                    .foregroundStyle(Theme.hint)
                    .multilineTextAlignment(.center)
                    .padding(4)
            }
        }
    }

    private var generateButton: some View {
        Button {
            generateTask?.cancel()
            generateTask = Task { await generate() }
        } label: {
            Text(L(isGenerating ? "正在生成试妆效果" : L("生成试妆效果")))
                .font(Theme.pingfang(16))
                .foregroundStyle(generateLooksReady ? Color.white : Theme.hint)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Capsule().fill(generateLooksReady ? Theme.buttonBlack : Theme.line))
        }
        .buttonStyle(.plain)
        .disabled(!canGenerate)
        .accessibilityHint(L(canGenerate ? "生成后查看示例效果" : L("请先上传一张正面清晰的照片")))
    }

    private func updateSelection(_ change: (inout TryOnSelection) -> Void) {
        guard var current = selection else { return }
        change(&current)
        selection = current
    }

    private func loadOptions() async {
        loadFailed = false
        do {
            let loaded = try await client.fetchTryOnOptions()
            options = loaded
            if selection == nil {
                selection = loaded.initialSelection(
                    presetPackageID: presetPackageID,
                    presetStyle: presetStyle
                )
            }
            if selection == nil {
                loadFailed = true
            }
        } catch {
            options = nil
            loadFailed = true
        }
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        do {
            guard let picked = try await item.loadTransferable(type: PickedPhoto.self) else {
                photoMessage = L("需要允许访问相册。可以在手机设置中开启权限。")
                return
            }
            await acceptPhoto(picked.data)
        } catch {
            photoMessage = L("需要允许访问相册。可以在手机设置中开启权限。")
        }
    }

    private func acceptPhoto(_ data: Data) async {
        photoToken += 1
        let token = photoToken
        photoMessage = nil
        generateMessage = nil
        guard let image = UIImage(data: data) else {
            preview = nil
            acceptedJPEG = nil
            photoMessage = TryOnPhotoResult.unclear.message
            isCheckingPhoto = false
            return
        }
        preview = image
        isCheckingPhoto = true
        defer {
            if token == photoToken {
                isCheckingPhoto = false
            }
        }
        do {
            let result = try await client.uploadTryOnPhoto(jpeg: data)
            guard token == photoToken else { return }
            if result.accepted {
                acceptedJPEG = data
                photoMessage = nil
            } else {
                acceptedJPEG = nil
                photoMessage = result.message ?? TryOnPhotoResult.unclear.message
            }
        } catch {
            guard token == photoToken else { return }
            acceptedJPEG = nil
            photoMessage = TryOnPhotoResult.unclear.message
        }
    }

    /// 模拟器往往没有相机。产品说明的未授权提示是：需要允许访问相机，可以在设置里开启。
    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            photoMessage = L("需要允许访问相机。可以在手机设置中开启权限。")
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showCamera = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { allowed in
                Task { @MainActor in
                    if allowed {
                        showCamera = true
                    } else {
                        photoMessage = L("需要允许访问相机。可以在手机设置中开启权限。")
                    }
                }
            }
        default:
            photoMessage = L("需要允许访问相机。可以在手机设置中开启权限。")
        }
    }

    private func generate() async {
        guard let jpeg = acceptedJPEG, let selection else { return }
        isGenerating = true
        generateMessage = nil
        defer { isGenerating = false }
        do {
            let effect = try await client.generateTryOnEffect(jpeg: jpeg, selection: selection)
            guard !Task.isCancelled else { return }
            effects.append(effect)
            focusEffectID = effect.id
            showResult = true
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            generateMessage = L("生成失败，请重试")
        }
    }

    /// 选了套餐就按那一套预约，不加项。没选套餐就按这次试妆的造型预约。
    private func openBooking(_ effect: TryOnEffect) async {
        guard !isOpeningBooking else { return }
        isOpeningBooking = true
        defer { isOpeningBooking = false }
        if let id = effect.selection.packageID {
            if let detail = try? await client.fetchExperiencePackage(id: id) {
                bookingSubject = .package(detail.package, addOns: [])
                showBooking = true
                return
            }
        }
        let looks = (try? await client.fetchHomeRunwayLooks(category: nil)) ?? []
        bookingSubject = .tryOn(effect, looks: looks)
        showBooking = true
    }

    /// 注销之后，还留在这一页上的照片和这次生成的效果一起丢掉。
    /// 选中的款式不动。预约下单如果还开着，不在这里关掉，由那一页自己清掉填写的内容。
    private func discardUploadedTryOn() {
        generateTask?.cancel()
        generateTask = nil
        photoToken += 1
        preview = nil
        acceptedJPEG = nil
        pickerItem = nil
        photoMessage = nil
        generateMessage = nil
        isCheckingPhoto = false
        isGenerating = false
        effects = []
        focusEffectID = nil
        showResult = false
        showRunway = false
        runwaySample = nil
        showCamera = false
        Task {
            try? await client.deleteTryOnPhoto()
        }
    }

    private func deletePhoto() {
        showResult = false
        preview = nil
        acceptedJPEG = nil
        photoMessage = nil
        generateMessage = nil
        effects = []
        focusEffectID = nil
        photoToken += 1
        isCheckingPhoto = false
        Task {
            try? await client.deleteTryOnPhoto()
        }
    }
}

private struct PickedPhoto: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            PickedPhoto(data: data)
        }
    }
}

private struct TryOnPrivacySheet: View {
    @Environment(\.languageRuntime) private var languageRuntime
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = languageRuntime.revision
        VStack(alignment: .leading, spacing: 0) {
            Text(L("隐私说明"))
                .font(Theme.songti(24))
                .foregroundStyle(Theme.title)
            Text(L("照片只用来生成试妆效果。"))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 16)
            Text(L("你可以删除已上传的照片，以及已经生成的效果。"))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("这一版显示的是示例效果图。"))
                .font(Theme.pingfang(15))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 8)
            Spacer(minLength: 24)
            Button {
                dismiss()
            } label: {
                Text(L("知道了"))
                    .font(Theme.pingfang(16))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().fill(Theme.buttonBlack))
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background)
    }
}

#Preview(L("试妆")) {
    TryOnView(
        presetPackageID: nil,
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {}
    )
}

#Preview(L("从雅集进入")) {
    TryOnView(
        presetPackageID: "package-gathering",
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {}
    )
}
