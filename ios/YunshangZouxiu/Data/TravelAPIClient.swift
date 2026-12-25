import Foundation

/// 客人端访问 1.1a 横店旅拍接口。页面不直接拼地址。
enum TravelAPIConfig {
    /// 正式站点。线上还没升到 1.1a 时，造型接口会 404，页面回退本地数据。
    static let productionBase = URL(string: "https://yszx8.cn")!

    /// 模拟器优先连本机 1.1a 服务，方便对照后台排班和成片。真机走正式站点。
    static var candidateBases: [URL] {
        var bases: [URL] = []
        #if targetEnvironment(simulator)
        if let local = URL(string: "http://127.0.0.1:8080") {
            bases.append(local)
        }
        #endif
        bases.append(productionBase)
        return bases
    }
}

enum TravelAPIError: Error {
    case unavailable
    case hint(String)
}

actor TravelAPIClient {
    static let shared = TravelAPIClient()

    private let session: URLSession
    private var resolvedBase: URL?

    init(session: URLSession = TravelAPIClient.makeSession()) {
        self.session = session
    }

    private static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 30
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    func fetchLooks(category: String?) async throws -> [TravelLookCard] {
        var path = "/api/looks"
        if let category, !category.isEmpty, category != "全部" {
            var components = URLComponents()
            components.queryItems = [URLQueryItem(name: "分类", value: category)]
            if let query = components.percentEncodedQuery {
                path += "?\(query)"
            }
        }
        return try await get(path, as: [TravelLookCard].self)
    }

    func fetchLook(number: String) async throws -> TravelLookCard {
        try await get("/api/looks/\(number)", as: TravelLookCard.self)
    }

    func fetchPartnerPlaces(city: String) async throws -> RemotePartnerPlaceList {
        var path = "/api/partner-places"
        if !city.isEmpty {
            var components = URLComponents()
            components.queryItems = [URLQueryItem(name: "城市", value: city)]
            if let query = components.percentEncodedQuery {
                path += "?\(query)"
            }
        }
        return try await get(path, as: RemotePartnerPlaceList.self)
    }

    func fetchPartnerPlaceDetail(id: String) async throws -> RemotePartnerPlaceDetail {
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return try await get("/api/partner-places/\(encodedID)", as: RemotePartnerPlaceDetail.self)
    }

    func resolvedMediaURL(path: String) async -> URL? {
        let raw = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if let absolute = URL(string: raw), absolute.scheme == "http" || absolute.scheme == "https" {
            return absolute
        }
        let base = await activeBase()
        let relative = raw.hasPrefix("/") ? raw : "/\(raw)"
        return URL(string: relative, relativeTo: base)?.absoluteURL
    }

    func createOrder(_ body: TravelOrderCreateBody) async throws -> TravelBookingOrder {
        try await post("/api/orders", body: body, as: TravelBookingOrder.self)
    }

    func fetchMyOrders(phone: String) async throws -> [TravelBookingOrder] {
        if phone.isEmpty {
            return try await get("/api/orders/mine", as: [TravelBookingOrder].self)
        }
        let encoded = phone.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? phone
        return try await get("/api/orders/mine?phone=\(encoded)", as: [TravelBookingOrder].self)
    }

    func fetchOrder(id: String, phone: String) async throws -> TravelBookingOrder {
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        if phone.isEmpty {
            return try await get("/api/orders/\(encodedID)", as: TravelBookingOrder.self)
        }
        let encodedPhone = phone.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? phone
        return try await get("/api/orders/\(encodedID)?phone=\(encodedPhone)", as: TravelBookingOrder.self)
    }

    func fetchBuddyGroups(shootDate: String?, scenicSpot: String?, session: String?) async throws -> [BuddyGroupCard] {
        try await get(BuddyPlazaFilter.query(shootDate: shootDate, scenicSpot: scenicSpot, session: session), as: [BuddyGroupCard].self)
    }

    func fetchBuddyGroup(id: String) async throws -> BuddyGroupDetail {
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return try await get("/api/buddy-groups/\(encodedID)", as: BuddyGroupDetail.self)
    }

    func createBuddyGroup(_ body: BuddyCreateBody) async throws -> BuddyMutationResult {
        try await post("/api/buddy-groups", body: body, as: BuddyMutationResult.self)
    }

    func joinBuddyGroup(id: String, body: BuddyJoinBody) async throws -> BuddyMutationResult {
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return try await post("/api/buddy-groups/\(encodedID)/join", body: body, as: BuddyMutationResult.self)
    }

    func leaveBuddyGroup(id: String, phone: String) async throws -> BuddyMutationResult {
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return try await post("/api/buddy-groups/\(encodedID)/leave", body: BuddyLeaveBody(phone: phone), as: BuddyMutationResult.self)
    }

    func sendSMSCode(phone: String) async throws -> SMSSendResult {
        try await post("/api/auth/sms/send", body: SMSSendBody(phone: phone), as: SMSSendResult.self)
    }

    func verifySMSCode(phone: String, code: String) async throws -> SMSVerifyResult {
        try await post("/api/auth/sms/verify", body: SMSVerifyBody(phone: phone, code: code), as: SMSVerifyResult.self)
    }

    func loginWithApple(identityToken: String, authorizationCode: String, nonce: String, fullName: String) async throws -> SMSVerifyResult {
        try await post(
            "/api/auth/apple",
            body: AppleLoginBody(
                identityToken: identityToken,
                authorizationCode: authorizationCode,
                nonce: nonce,
                fullName: fullName
            ),
            as: SMSVerifyResult.self
        )
    }

    func deleteAccount() async throws {
        struct DeleteResult: Decodable {
            let result: String
            enum CodingKeys: String, CodingKey { case result = "注销结果" }
        }
        // 先记下当前登录会话。注销请求发出去之前，页面不能清掉钥匙串里的令牌。
        let token = GuestAuthToken.current
        _ = try await post(
            "/api/account/delete",
            body: [String: String](),
            as: DeleteResult.self,
            authorizationToken: token
        )
    }

    func fetchProfile() async throws -> GuestRemoteProfile {
        try await get("/api/profile", as: GuestRemoteProfile.self)
    }

    func updateProfile(nickname: String) async throws -> GuestRemoteProfile {
        try await put("/api/profile", body: ProfileUpdateBody(nickname: nickname), as: GuestRemoteProfile.self)
    }

    /// 成片地址可能是相对路径 `/api/delivery/{编号}`，读取时要带上当前手机号。
    func mediaURL(for item: TravelDeliveryItem, phone: String) async -> URL? {
        let raw = item.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if let absolute = URL(string: raw), absolute.scheme == "http" || absolute.scheme == "https" {
            return absolute
        }
        let base = await activeBase()
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let path = raw.hasPrefix("/") ? raw : "/\(raw)"
        components.path = path
        var items: [URLQueryItem] = []
        if !phone.isEmpty {
            items.append(URLQueryItem(name: "phone", value: phone))
        }
        if let token = GuestAuthToken.current, !token.isEmpty {
            items.append(URLQueryItem(name: "session", value: token))
        }
        components.queryItems = items.isEmpty ? nil : items
        return components.url
    }

    func downloadMedia(for item: TravelDeliveryItem, phone: String) async throws -> (Data, URL) {
        guard let url = await mediaURL(for: item, phone: phone) else {
            throw TravelAPIError.unavailable
        }
        var request = URLRequest(url: url)
        if let token = GuestAuthToken.current, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else {
            throw TravelAPIError.unavailable
        }
        return (data, url)
    }

    private func activeBase() async -> URL {
        if let resolvedBase { return resolvedBase }
        return TravelAPIConfig.candidateBases[0]
    }

    private func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        try await send(path: path, method: "GET", body: nil as Data?, as: type)
    }

    private func post<Body: Encodable, T: Decodable>(
        _ path: String,
        body: Body,
        as type: T.Type,
        authorizationToken: String? = nil
    ) async throws -> T {
        let data = try JSONEncoder().encode(body)
        return try await send(
            path: path,
            method: "POST",
            body: data,
            as: type,
            authorizationToken: authorizationToken
        )
    }

    private func put<Body: Encodable, T: Decodable>(_ path: String, body: Body, as type: T.Type) async throws -> T {
        let data = try JSONEncoder().encode(body)
        return try await send(path: path, method: "PUT", body: data, as: type)
    }

    private func send<T: Decodable>(
        path: String,
        method: String,
        body: Data?,
        as type: T.Type,
        authorizationToken: String? = nil
    ) async throws -> T {
        var lastError: Error = TravelAPIError.unavailable
        let bases: [URL]
        if let resolvedBase {
            bases = [resolvedBase] + TravelAPIConfig.candidateBases.filter { $0 != resolvedBase }
        } else {
            bases = TravelAPIConfig.candidateBases
        }
        for base in bases {
            do {
                let value = try await perform(
                    base: base,
                    path: path,
                    method: method,
                    body: body,
                    as: type,
                    authorizationToken: authorizationToken
                )
                resolvedBase = base
                return value
            } catch let error as TravelAPIError {
                if case .hint = error {
                    throw error
                }
                lastError = error
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private func perform<T: Decodable>(
        base: URL,
        path: String,
        method: String,
        body: Data?,
        as type: T.Type,
        authorizationToken: String? = nil
    ) async throws -> T {
        guard let url = URL(string: path, relativeTo: base)?.absoluteURL else {
            throw TravelAPIError.unavailable
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let token = authorizationToken ?? GuestAuthToken.current
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TravelAPIError.unavailable
        }
        if (200..<300).contains(http.statusCode) {
            do {
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                throw TravelAPIError.unavailable
            }
        }
        if let hint = try? JSONDecoder().decode(TravelAPIHint.self, from: data), !hint.hint.isEmpty {
            throw TravelAPIError.hint(hint.hint)
        }
        throw TravelAPIError.unavailable
    }
}

/// 造型接口失败时不打断浏览。成功结果记在这次打开应用里，清单和预约页可以再用。
@MainActor
final class TravelLookCatalog {
    static let shared = TravelLookCatalog()

    private var cards: [String: TravelLookCard] = [:]
    private var listUnavailable = false

    func remember(_ items: [TravelLookCard]) {
        for item in items {
            cards[item.number] = item
        }
        if !items.isEmpty {
            listUnavailable = false
        }
    }

    func cached(number: String) -> TravelLookCard? {
        cards[number]
    }

    func markListUnavailable() {
        listUnavailable = true
    }

    var remoteLooksUnavailable: Bool { listUnavailable }

    func look(number: String) async -> TravelLookCard? {
        if let cached = cards[number] {
            return cached
        }
        do {
            let card = try await TravelAPIClient.shared.fetchLook(number: number)
            cards[number] = card
            return card
        } catch {
            return nil
        }
    }
}
