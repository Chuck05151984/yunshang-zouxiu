import Foundation

/// 客人端向服务端要数据的地方。页面只跟这一层打交道。
/// 第一版读 SampleData。以后接真实服务时，改这一层的实现，页面尽量不动。
enum GuestDataError: Error {
    case lookListMissing
    case packageMissing
    case placeMissing
    case dramaMissing
    case tryOnFailed
    case notLoggedIn
}

/// 登录没通过时的原因。页面用中文说给客人听。
enum GuestLoginError: Error {
    case invalidPhone
    case incorrectCode
    case hint(String)
    case unavailable
}

/// 登录成功后交给 App 的凭证。会话令牌、账号编号、手机号和昵称会写入钥匙串。
/// 苹果登录的账号可以没有手机号，账号编号不依赖手机号。
struct GuestLogin: Equatable {
    let accountID: String
    let phoneDigits: String
    let token: String
    let nickname: String
    let maskedPhone: String

    init(
        phoneDigits: String,
        token: String,
        nickname: String? = nil,
        maskedPhone: String? = nil,
        accountID: String? = nil
    ) {
        let resolvedAccount = {
            let given = (accountID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return given.isEmpty ? phoneDigits : given
        }()
        self.accountID = resolvedAccount
        self.phoneDigits = phoneDigits
        self.token = token
        let nicknameSeed = phoneDigits.isEmpty ? resolvedAccount : phoneDigits
        self.nickname = GuestProfileIdentity.resolvedNickname(phone: nicknameSeed, serverNickname: nickname ?? "")
        self.maskedPhone = GuestProfileIdentity.resolvedMaskedPhone(phone: phoneDigits, serverMasked: maskedPhone ?? "")
    }
}

protocol GuestDataAccessing {
    /// 获取首页走秀造型。分类不传就是全部。
    func fetchHomeRunwayLooks(category: RunwayCategory?) async throws -> [RunwayLook]

    /// 获取造型清单。参数是首页当前定格的那一套。
    func fetchLookList(for look: RunwayLook) async throws -> LookListContent

    /// 获取套餐列表。分类不传就是全部。示例套餐都是已上架的。
    func fetchExperiencePackages(category: PackageCategory?) async throws -> [ExperiencePackage]

    /// 获取套餐详情。参数是列表里点开的那一套。
    func fetchExperiencePackage(id: String) async throws -> ExperiencePackageDetail

    /// 获取仪式专区。专区不传就是全部：婚服、成人礼、节日。浏览不用登录。
    /// 第一版是设计图上的三行示例，价格沿用已有仪式礼服。
    func fetchCeremonyOfferings(zone: CeremonyZone?) async throws -> [CeremonyOffering]

    /// 获取合作地点。按城市列出合作中的景区、酒店、旅拍点。浏览不用登录。
    /// 已暂停的不返回。第一版是三个城市各三行示例。
    func fetchPartnerPlaces(city: PartnerCity) async throws -> [PartnerPlace]

    /// 获取地点可约套餐。选中一个地点后，在本页显示景点和可约套餐。浏览不用登录。
    func fetchPartnerPlaceDetail(id: String) async throws -> PartnerPlaceDetail

    /// 获取剧集列表。剧名关键字不传就是热门全部，按热度从高到低。
    /// 传了剧名，只返回名称里包含这些字的剧。浏览不用登录。
    func fetchDramas(nameKeyword: String?) async throws -> [DramaSeries]

    /// 获取剧集详情。参数是列表里点开的那一部。浏览不用登录。
    func fetchDrama(id: String) async throws -> DramaSeries

    /// 获取试妆选项。款式、妆容、发型和可以选的套餐造型。
    func fetchTryOnOptions() async throws -> TryOnOptions

    /// 上传试妆照片。不合格时不抛错，用提示语说明。
    func uploadTryOnPhoto(jpeg: Data) async throws -> TryOnPhotoResult

    /// 生成试妆效果。预留接口，第一版返回示例效果图。
    /// 以后换成真实的图片生成时，改这一层，页面仍调用这个方法。
    func generateTryOnEffect(jpeg: Data, selection: TryOnSelection) async throws -> TryOnEffect

    /// 生成走秀视频。预留接口，第一版没有视频文件，返回当前试妆效果对应的示例图。
    /// 以后换成真实视频时，改这一层，页面仍调用这个方法。
    func generateRunwayVideo(effect: TryOnEffect) async throws -> RunwayVideoSample

    /// 删除已上传的照片和生成的效果在服务端的副本。第一版照片留在页面上，这里先把接口留出来。
    func deleteTryOnPhoto() async throws

    /// 获取验证码。对接短信发送接口，返回给页面的是中文提示。
    func requestVerificationCode(phoneDigits: String) async throws -> String

    /// 客人登录。手机号加验证码。成功时返回登录凭证。
    func login(phoneDigits: String, code: String) async throws -> GuestLogin

    /// 通过 Apple 登录。成功时返回与短信登录同样的登录态。
    func loginWithApple(identityToken: String, authorizationCode: String, nonce: String, fullName: String) async throws -> GuestLogin

    /// 获取我的订单。按约定要登录后才能看自己的订单。
    /// 打开这一页之前，调用方已经确认登录。
    /// 这次打开应用里提交的预约排在前面，后面是原来的三笔示例。
    func fetchMyOrders() async throws -> [GuestOrder]

    /// 获取个人信息。查看「我的」这一版不要求登录，这里直接返回示例用户。
    func fetchPersonalProfile() async throws -> GuestProfile

    /// 获取收货地址。刚打开时收货地址页按设计图列出这些示例。
    /// 「我的」不要求登录，直接返回示例。不接服务端。
    /// 这次打开应用里的修改不写回这里，记在 SessionShippingAddresses。
    func fetchShippingAddresses() async throws -> [ShippingAddress]

    /// 获取当前登录账号在「我的」上的试妆和走秀缩略图。未登录或新账号返回空列表。
    func fetchMyTryOnsAndRunways() async throws -> MySavedLooks

    /// 获取当前登录账号保存过的试妆。未登录或新账号返回空列表。
    func fetchSavedTryOns() async throws -> [SavedTryOn]

    /// 获取当前登录账号保存过的走秀。未登录或新账号返回空列表。
    func fetchSavedRunways() async throws -> [SavedRunway]

    /// 把一次试妆效果记到当前登录账号名下。
    func saveTryOn(_ item: SavedTryOn) async throws

    /// 把一段走秀记到当前登录账号名下。
    func saveRunway(_ item: SavedRunway) async throws

    /// 从当前登录账号名下删除一张试妆。
    func deleteSavedTryOn(id: String) async throws

    /// 从当前登录账号名下删除一段走秀。
    func deleteSavedRunway(id: String) async throws

    /// 获取会员中心。浏览这一版不要求登录，直接返回示例。
    /// 方案价格文档没给，等级名称也没写，这里都不返回。
    /// 这个方法只返回示例，不改会员状态。开通和续费记在 SessionMembership。
    func fetchMembershipCenter() async throws -> MembershipCenter

    /// 提交预约。按约定要登录后才能提交。点「提交订单」时，页面会先确认登录。
    /// 第一版不接服务端，也不接支付。成功时订单状态是已预约，押金状态是已收。
    /// 费用和押金按提交的数字原样记上一笔，出现在「我的订单」最上面。关掉应用就没有了。
    func submitReservation(_ submission: ReservationSubmission) async throws -> ReservationReceipt
}

struct SampleGuestDataAccess: GuestDataAccessing {
    func fetchHomeRunwayLooks(category: RunwayCategory?) async throws -> [RunwayLook] {
        do {
            let cards = try await TravelAPIClient.shared.fetchLooks(category: category?.rawValue)
            await MainActor.run {
                TravelLookCatalog.shared.remember(cards)
            }
            let looks = cards.compactMap { $0.asRunwayLook() }
            if !looks.isEmpty {
                return looks
            }
        } catch {
            await MainActor.run {
                TravelLookCatalog.shared.markListUnavailable()
            }
        }
        let looks = SampleData.homeRunwayLooks
        guard let category else { return looks }
        return looks.filter { $0.category == category }
    }

    func fetchLookList(for look: RunwayLook) async throws -> LookListContent {
        guard let list = SampleData.lookList(number: look.number) else {
            throw GuestDataError.lookListMissing
        }
        return list
    }

    func fetchExperiencePackages(category: PackageCategory?) async throws -> [ExperiencePackage] {
        let packages = SampleData.experiencePackages
        guard let category else { return packages }
        return packages.filter { $0.category == category }
    }

    func fetchExperiencePackage(id: String) async throws -> ExperiencePackageDetail {
        guard let package = SampleData.experiencePackages.first(where: { $0.id == id }) else {
            throw GuestDataError.packageMissing
        }
        return ExperiencePackageDetail(package: package, addOns: SampleData.packageAddOns)
    }

    func fetchCeremonyOfferings(zone: CeremonyZone?) async throws -> [CeremonyOffering] {
        let offerings = SampleData.ceremonyOfferings
        guard let zone else { return offerings }
        return offerings.filter { $0.zone == zone }
    }

    func fetchPartnerPlaces(city: PartnerCity) async throws -> [PartnerPlace] {
        do {
            let remote = try await TravelAPIClient.shared.fetchPartnerPlaces(city: city.rawValue)
            return remote.places.compactMap { $0.asPartnerPlace() }.filter { $0.city == city }
        } catch {
            return SampleData.partnerPlaces(in: city)
        }
    }

    func fetchPartnerPlaceDetail(id: String) async throws -> PartnerPlaceDetail {
        do {
            let remote = try await TravelAPIClient.shared.fetchPartnerPlaceDetail(id: id)
            if let detail = remote.asDetail() {
                return detail
            }
        } catch {
            // 服务器不可用或接口不存在时，回退到应用内示例。
        }
        guard let detail = SampleData.partnerPlaceDetail(id: id) else {
            throw GuestDataError.placeMissing
        }
        return detail
    }

    func fetchDramas(nameKeyword: String?) async throws -> [DramaSeries] {
        SampleData.dramas(matching: nameKeyword)
    }

    func fetchDrama(id: String) async throws -> DramaSeries {
        guard let drama = SampleData.drama(id: id) else {
            throw GuestDataError.dramaMissing
        }
        return drama
    }

    func fetchTryOnOptions() async throws -> TryOnOptions {
        SampleData.tryOnOptions()
    }

    func uploadTryOnPhoto(jpeg: Data) async throws -> TryOnPhotoResult {
        await TryOnPhotoCheck.evaluate(jpeg: jpeg)
    }

    func generateTryOnEffect(jpeg: Data, selection: TryOnSelection) async throws -> TryOnEffect {
        guard !jpeg.isEmpty else { throw GuestDataError.tryOnFailed }
        try await Task.sleep(nanoseconds: 900_000_000)
        return SampleData.makeTryOnEffect(selection: selection)
    }

    func generateRunwayVideo(effect: TryOnEffect) async throws -> RunwayVideoSample {
        SampleData.makeRunwayVideo(effect: effect)
    }

    func deleteTryOnPhoto() async throws {
        // 第一版没有把照片存到服务端。页面自己清掉预览和效果。接口留在这里。
    }

    func requestVerificationCode(phoneDigits: String) async throws -> String {
        guard MainlandMobile.isValid(phoneDigits) else {
            throw GuestLoginError.invalidPhone
        }
        do {
            let result = try await TravelAPIClient.shared.sendSMSCode(phone: phoneDigits)
            let hint = result.displayHint
            return hint.isEmpty ? "验证码已发送" : hint
        } catch let TravelAPIError.hint(hint) {
            throw GuestLoginError.hint(hint)
        } catch {
            if phoneDigits == BuddyReviewAccount.phone {
                return "演示账号可直接使用固定验证码登录"
            }
            throw GuestLoginError.unavailable
        }
    }

    func login(phoneDigits: String, code: String) async throws -> GuestLogin {
        guard MainlandMobile.isValid(phoneDigits) else {
            throw GuestLoginError.invalidPhone
        }
        let entered = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entered.isEmpty else {
            throw GuestLoginError.hint("请填写验证码")
        }
        do {
            let result = try await TravelAPIClient.shared.verifySMSCode(phone: phoneDigits, code: entered)
            let token = result.token
            guard !token.isEmpty else {
                throw GuestLoginError.unavailable
            }
            let phone = result.phone.isEmpty ? phoneDigits : result.phone
            return GuestLogin(
                phoneDigits: phone,
                token: token,
                nickname: result.nickname,
                maskedPhone: result.maskedPhone,
                accountID: result.accountID
            )
        } catch let TravelAPIError.hint(hint) {
            if phoneDigits == BuddyReviewAccount.phone, entered == BuddyReviewAccount.code {
                return GuestLogin(phoneDigits: phoneDigits, token: "review-\(phoneDigits)", nickname: "林晚")
            }
            if hint.contains("验证码不正确") {
                throw GuestLoginError.incorrectCode
            }
            throw GuestLoginError.hint(hint)
        } catch {
            if phoneDigits == BuddyReviewAccount.phone, entered == BuddyReviewAccount.code {
                return GuestLogin(phoneDigits: phoneDigits, token: "review-\(phoneDigits)", nickname: "林晚")
            }
            throw GuestLoginError.unavailable
        }
    }

    func loginWithApple(identityToken: String, authorizationCode: String, nonce: String, fullName: String) async throws -> GuestLogin {
        do {
            let result = try await TravelAPIClient.shared.loginWithApple(
                identityToken: identityToken,
                authorizationCode: authorizationCode,
                nonce: nonce,
                fullName: fullName
            )
            let token = result.token
            guard !token.isEmpty else {
                throw GuestLoginError.unavailable
            }
            let accountID = result.accountID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !accountID.isEmpty else {
                throw GuestLoginError.unavailable
            }
            return GuestLogin(
                phoneDigits: result.phone,
                token: token,
                nickname: result.nickname,
                maskedPhone: result.maskedPhone,
                accountID: accountID
            )
        } catch let TravelAPIError.hint(hint) {
            throw GuestLoginError.hint(hint)
        } catch {
            throw GuestLoginError.unavailable
        }
    }

    func fetchMyOrders() async throws -> [GuestOrder] {
        SubmittedReservationOrders.shared.prefixed(onto: SampleData.myOrders)
    }

    func fetchPersonalProfile() async throws -> GuestProfile {
        if let token = GuestAuthToken.current, !token.isEmpty {
            do {
                let remote = try await TravelAPIClient.shared.fetchProfile()
                let stored = GuestSessionStore.load()
                let phone = remote.phone.isEmpty ? (stored?.phoneDigits ?? "") : remote.phone
                let account = remote.accountID.isEmpty ? (stored?.accountID ?? phone) : remote.accountID
                return GuestProfile(
                    nickname: GuestProfileIdentity.resolvedNickname(phone: phone.isEmpty ? account : phone, serverNickname: remote.nickname),
                    maskedPhone: GuestProfileIdentity.resolvedMaskedPhone(phone: phone, serverMasked: remote.maskedPhone)
                )
            } catch {
                if let login = GuestSessionStore.load() {
                    return GuestProfile(nickname: login.nickname, maskedPhone: login.maskedPhone)
                }
            }
        }
        return SampleData.guestProfile
    }

    func fetchShippingAddresses() async throws -> [ShippingAddress] {
        SampleData.shippingAddresses
    }

    func fetchMyTryOnsAndRunways() async throws -> MySavedLooks {
        AccountLookStore.shared.looks(phone: GuestSessionStore.load()?.accountID)
    }

    func fetchSavedTryOns() async throws -> [SavedTryOn] {
        AccountLookStore.shared.tryOns(phone: GuestSessionStore.load()?.accountID)
    }

    func fetchSavedRunways() async throws -> [SavedRunway] {
        AccountLookStore.shared.runways(phone: GuestSessionStore.load()?.accountID)
    }

    func saveTryOn(_ item: SavedTryOn) async throws {
        guard AccountLookStore.shared.saveTryOn(phone: GuestSessionStore.load()?.accountID, item: item) else {
            throw GuestDataError.notLoggedIn
        }
    }

    func saveRunway(_ item: SavedRunway) async throws {
        guard AccountLookStore.shared.saveRunway(phone: GuestSessionStore.load()?.accountID, item: item) else {
            throw GuestDataError.notLoggedIn
        }
    }

    func deleteSavedTryOn(id: String) async throws {
        _ = AccountLookStore.shared.deleteTryOn(phone: GuestSessionStore.load()?.accountID, id: id)
    }

    func deleteSavedRunway(id: String) async throws {
        _ = AccountLookStore.shared.deleteRunway(phone: GuestSessionStore.load()?.accountID, id: id)
    }

    func fetchMembershipCenter() async throws -> MembershipCenter {
        SampleData.membershipCenter
    }

    func submitReservation(_ submission: ReservationSubmission) async throws -> ReservationReceipt {
        let order = SubmittedReservationOrders.shared.record(submission)
        return ReservationReceipt(
            orderStatus: order.status,
            packageFee: order.packageFee,
            depositAmount: order.depositAmount
        )
    }
}

/// 这次打开应用里刚提交的预约。关掉应用就没有，也不交给服务端。
/// 预约下单和我的订单拿到的是同一份示例入口的副本，所以记在这一处，两边打开都能看见。
private final class SubmittedReservationOrders {
    static let shared = SubmittedReservationOrders()

    private let lock = NSLock()
    /// 新的在前面。
    private var orders: [GuestOrder] = []

    func record(_ submission: ReservationSubmission, now: Date = Date()) -> GuestOrder {
        lock.lock()
        defer { lock.unlock() }
        var taken = Set(SampleData.myOrders.map(\.orderNumber))
        taken.formUnion(orders.map(\.orderNumber))
        let order = GuestOrder(
            orderNumber: Self.nextOrderNumber(taken: taken, now: now),
            packageID: submission.packageID ?? "",
            packageName: submission.subjectName,
            imageName: submission.imageName,
            detailImageName: nil,
            detailLine: submission.detailLine,
            dateLabel: BookingSample.dateLabel(for: submission.date),
            timeLabel: submission.timeLabel,
            size: submission.size,
            delivery: submission.delivery,
            contactName: submission.contactName,
            address: submission.address,
            packageFee: submission.packageFee,
            status: .reserved,
            depositAmount: submission.depositAmount,
            depositStatus: .collected,
            justSubmitted: true
        )
        orders.insert(order, at: 0)
        return order
    }

    func prefixed(onto samples: [GuestOrder]) -> [GuestOrder] {
        lock.lock()
        defer { lock.unlock() }
        return orders + samples
    }

    /// 注销账号时丢掉这次提交的预约。原来的示例订单不在这份里。
    func clear() {
        lock.lock()
        orders.removeAll()
        lock.unlock()
    }

    /// 和已有订单一样：YS 加上年月日，再加两位序号。不和已经有的订单号重复。
    private static func nextOrderNumber(taken: Set<String>, now: Date) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        let year = parts.year ?? 2026
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        let dayPrefix = String(format: "YS%04d%02d%02d", year, month, day)
        var sequence = 1
        while true {
            let suffix = sequence < 100 ? String(format: "%02d", sequence) : String(sequence)
            let number = dayPrefix + suffix
            if !taken.contains(number) {
                return number
            }
            sequence += 1
        }
    }
}

/// 这次打开应用里提交过的预约。示例订单不在这里。
enum SubmittedReservations {
    /// 注销账号时丢掉这些预约。原来的三笔示例还在，下次查看订单仍能看见。
    static func clear() {
        SubmittedReservationOrders.shared.clear()
    }
}
