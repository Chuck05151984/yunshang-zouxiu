import SwiftUI

/// 剧集详情。从剧集同款点一部剧或「查看」进来，左上角返回回到列表。
/// 点相似造型卡片，打开已有的套餐详情。
/// 「用我的照片试穿」打开试妆，并选中这套对应的已有款式或套餐。对不上就不新造造型。
/// 「预约这套」打开已有的预约下单，带上这一套对应的套餐，不加项。返回回到这一页。
struct DramaDetailView: View {
    @Environment(\.languageRuntime) private var languageRuntime
    let dramaID: String
    private let client: GuestDataAccessing
    let draft: ReservationDraft
    var onBack: () -> Void
    var onGoHome: () -> Void
    var onOpenPackages: () -> Void
    var onOpenTryOn: () -> Void
    var onOpenOrders: () -> Void
    var onOpenProfile: () -> Void

    @State private var drama: DramaSeries?
    @State private var loadFailed = false
    @State private var openedPackageID: String?
    @State private var showTryOn = false
    @State private var tryOnPackageID: String?
    @State private var tryOnStyle: HanfuStyle?
    @State private var showBooking = false
    @State private var bookingSubject: BookingSubject?
    @State private var isOpeningBooking = false
    @State private var showReservationCart = false
    @State private var pendingLogin: PendingLogin?

    init(
        dramaID: String,
        client: GuestDataAccessing,
        draft: ReservationDraft,
        onBack: @escaping () -> Void,
        onGoHome: @escaping () -> Void,
        onOpenPackages: @escaping () -> Void,
        onOpenTryOn: @escaping () -> Void,
        onOpenOrders: @escaping () -> Void,
        onOpenProfile: @escaping () -> Void
    ) {
        self.dramaID = dramaID
        self.client = client
        self.draft = draft
        self.onBack = onBack
        self.onGoHome = onGoHome
        self.onOpenPackages = onOpenPackages
        self.onOpenTryOn = onOpenTryOn
        self.onOpenOrders = onOpenOrders
        self.onOpenProfile = onOpenProfile
    }

    var body: some View {
        let _ = languageRuntime.revision
        VStack(spacing: 0) {
            DramaTopBar(draft: draft, onBack: onBack, onOpenCart: { showReservationCart = true })
            content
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
            await load()
        }
        .overlay {
            if showTryOn {
                TryOnView(
                    presetPackageID: tryOnPackageID,
                    presetStyle: tryOnStyle,
                    client: client,
                    draft: draft,
                    onBack: { showTryOn = false },
                    onGoHome: onGoHome,
                    onOpenPackages: {
                        showTryOn = false
                        onOpenPackages()
                    },
                    onOpenOrders: {
                        showTryOn = false
                        onOpenOrders()
                    },
                    onOpenProfile: {
                        showTryOn = false
                        onOpenProfile()
                    }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showTryOn)
        .overlay {
            if let openedPackageID {
                PackageDetailView(
                    packageID: openedPackageID,
                    client: client,
                    draft: draft,
                    onBack: { self.openedPackageID = nil },
                    onGoHome: onGoHome,
                    onOpenPackages: onOpenPackages
                )
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: openedPackageID)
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

    @ViewBuilder
    private var content: some View {
        if let drama {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(drama)
                    if drama.looks.isEmpty {
                        Text(L("这部剧的相似造型正在准备中"))
                            .font(Theme.pingfang(14))
                            .foregroundStyle(Theme.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.pageInset)
                            .padding(.top, 28)
                    } else {
                        ForEach(Array(drama.looks.enumerated()), id: \.element.id) { index, look in
                            VStack(spacing: 0) {
                                if index > 0 {
                                    Rectangle()
                                        .fill(Theme.line)
                                        .frame(height: 1)
                                        .padding(.horizontal, Theme.pageInset)
                                        .padding(.top, 12)
                                }
                                lookBlock(look)
                            }
                        }
                        Text(L("以下为风格相似的造型，图片为本店自有拍摄"))
                            .font(Theme.pingfang(11))
                            .foregroundStyle(Theme.whisper)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.pageInset)
                            .padding(.top, 12)
                            .padding(.bottom, 16)
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loadFailed {
            Text(L("这部剧暂时没有打开"))
                .font(Theme.pingfang(14))
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
        } else {
            placeholders
        }
    }

    private func header(_ drama: DramaSeries) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L(drama.genre))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L(drama.name))
                .font(Theme.songti(26))
                .tracking(2)
                .foregroundStyle(Theme.title)
                .padding(.top, 4)
            Text(L(drama.summary))
                .font(Theme.pingfang(12))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lookBlock(_ look: DramaRoleLook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L(look.roleName))
                .font(Theme.pingfang(11))
                .tracking(2)
                .foregroundStyle(Theme.hint)
            Text(L(look.costumeName))
                .font(Theme.songti(16))
                .tracking(1)
                .foregroundStyle(Theme.title)
                .padding(.top, 3)

            Button {
                openedPackageID = look.similar.packageID
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    DramaPhoto(
                        imageName: look.similar.imageName,
                        focusX: look.similar.imageFocusX,
                        focusY: look.similar.imageFocusY,
                        width: 72,
                        height: 92,
                        fallback: look.similar.name
                    )
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L(look.similar.name))
                            .font(Theme.songti(17))
                            .tracking(1)
                            .foregroundStyle(Theme.title)
                        Text(L("风格相似"))
                            .font(Theme.pingfang(12))
                            .foregroundStyle(Theme.secondary)
                            .padding(.top, 4)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(PriceFormat.yuan(look.similar.startingPrice))
                                .font(Theme.pingfang(13))
                                .foregroundStyle(Theme.title)
                            Text(L("起"))
                                .font(Theme.pingfang(11))
                                .foregroundStyle(Theme.hint)
                        }
                        .padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(DramaPressStyle())
            .accessibilityLabel(Lf("%@，风格相似，%@起", String(describing: look.similar.name), String(describing: PriceFormat.yuan(look.similar.startingPrice))))
            .accessibilityHint(L("打开套餐详情"))

            HStack(spacing: 8) {
                Button {
                    openTryOn(look)
                } label: {
                    Text(L("用我的照片试穿"))
                        .font(Theme.pingfang(12))
                        .tracking(1)
                        .foregroundStyle(Theme.body)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(Capsule().fill(Theme.background))
                        .overlay {
                            Capsule().stroke(Theme.line, lineWidth: 1)
                        }
                }
                .buttonStyle(DramaPressStyle())
                .accessibilityHint(L("打开试妆，并选中这套"))

                Button {
                    Task { await openBooking(look) }
                } label: {
                    Text(L("预约这套"))
                        .font(Theme.pingfang(12))
                        .tracking(1)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(Capsule().fill(Theme.buttonBlack))
                }
                .buttonStyle(DramaPressStyle())
                .accessibilityHint(L("打开预约下单"))
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, Theme.pageInset)
        .padding(.top, 10)
    }

    private var placeholders: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.placeholder)
                    .frame(width: 48, height: 12)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.placeholder)
                    .frame(width: 160, height: 26)
            }
            .padding(.horizontal, Theme.pageInset)
            .padding(.top, 8)
            ForEach(0 ..< 2, id: \.self) { _ in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.placeholder)
                        .frame(width: 72, height: 92)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.placeholder)
                            .frame(width: 96, height: 16)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.placeholder)
                            .frame(width: 64, height: 12)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Theme.pageInset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityLabel(L("正在加载剧集"))
    }

    private func openTryOn(_ look: DramaRoleLook) {
        tryOnPackageID = look.similar.packageID
        tryOnStyle = look.similar.tryOnStyle
        showTryOn = true
    }

    /// 和套餐详情的「预约这套」一样：带上这一套，不加项。这一页没有加项可选。
    /// 返回时只收起预约下单，剧集详情还在下面。
    private func openBooking(_ look: DramaRoleLook) async {
        guard !isOpeningBooking else { return }
        isOpeningBooking = true
        defer { isOpeningBooking = false }
        let packageID = look.similar.packageID
        guard let detail = try? await client.fetchExperiencePackage(id: packageID) else { return }
        bookingSubject = .package(detail.package, addOns: [])
        showBooking = true
    }

    private func load() async {
        let requested = dramaID
        loadFailed = false
        do {
            let loaded = try await client.fetchDrama(id: requested)
            guard requested == dramaID else { return }
            drama = loaded
        } catch {
            guard requested == dramaID else { return }
            drama = nil
            loadFailed = true
        }
    }
}

#Preview(L("示例剧集 A")) {
    DramaDetailView(
        dramaID: "drama-a",
        client: SampleGuestDataAccess(),
        draft: ReservationDraft(),
        onBack: {},
        onGoHome: {},
        onOpenPackages: {},
        onOpenTryOn: {},
        onOpenOrders: {},
        onOpenProfile: {}
    )
}
