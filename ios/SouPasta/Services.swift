import Foundation
import Security

struct ServiceError: LocalizedError {
    let message: String
    var status = 0
    var code: String? = nil

    var errorDescription: String? { message }
}

enum Keychain {
    private static let service = "app.soupasta.ios"

    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: key]
    }

    static func string(_ key: String) -> String? {
        var attributes = query(key)
        attributes[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(attributes as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String?, for key: String) {
        let attributes = query(key)
        guard let value else {
            SecItemDelete(attributes as CFDictionary)
            return
        }
        let data = Data(value.utf8)
        let result = SecItemUpdate(attributes as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if result == errSecItemNotFound {
            var item = attributes
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private enum HTTP {
    static let client: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.timeoutIntervalForRequest = 70
        config.timeoutIntervalForResource = 90
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }()

    static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await client.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw ServiceError(message: "Сервер не ответил. Попробуй ещё раз.")
        }
        guard (200..<300).contains(response.statusCode) else {
            let envelope = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if let string = envelope?["error"] as? String {
                throw ServiceError(message: string, status: response.statusCode, code: envelope?["code"] as? String)
            }
            let code = (envelope?["error"] as? [String: Any])?["message"] as? String
            throw ServiceError(message: firebaseMessage(code), status: response.statusCode, code: code)
        }
        return data
    }

    static func firebaseMessage(_ value: String?) -> String {
        switch value?.components(separatedBy: " : ").first {
        case "INVALID_LOGIN_CREDENTIALS", "INVALID_PASSWORD", "EMAIL_NOT_FOUND": "Проверь почту и пароль."
        case "WEAK_PASSWORD": "Пароль должен быть не короче восьми символов."
        case "EMAIL_EXISTS": "На эту почту уже зарегистрирован аккаунт."
        case "INVALID_EMAIL": "Проверь адрес электронной почты."
        case "TOO_MANY_ATTEMPTS_TRY_LATER": "Слишком много попыток. Попробуй позже."
        case "USER_DISABLED", "INVALID_REFRESH_TOKEN", "TOKEN_EXPIRED", "USER_NOT_FOUND", "INVALID_ID_TOKEN":
            "Войди в аккаунт ещё раз."
        default: "Не удалось выполнить запрос. Попробуй ещё раз."
        }
    }
}

actor SouPastaAPI {
    private static let base = URL(string: "https://soupasta.onrender.com/api/mobile/")!
    private let sessionKey = "store-session"
    private var token = Keychain.string("store-session")
    private var openingSession: Task<String, Error>?

    struct ShopStatus: Decodable { let addresses: [StoreAddress] }
    struct Options: Decodable { let products: [ProductOption]; let hint: String? }
    private struct MobileSession: Decodable { let token: String }
    private struct Variants: Decodable { let recipes: [Recipe] }
    private struct RecipeCall: Encodable {
        let dish: String?
        let pantry: [String]
        let servings: Int
        let maxTime: Int?
        let diets: [String]
        let recipeVibe: RecipeSettings.Vibe
        let kitchen: RecipeSettings.Kitchen
    }

    func recipes(_ input: RecipeRequest, settings: RecipeSettings) async throws -> [Recipe] {
        let call = RecipeCall(dish: input.kind == .dish ? input.text : nil, pantry: input.pantry,
                              servings: settings.servings, maxTime: settings.maxTime, diets: settings.diets,
                              recipeVibe: settings.recipeVibe, kitchen: settings.kitchen)
        let data = try JSONEncoder().encode(call)
        if input.kind == .dish {
            return [try await send("recipes/generate", data: data)]
        }
        let response: Variants = try await send("recipes/from-pantry", data: data)
        return response.recipes
    }

    func addresses() async throws -> [StoreAddress] {
        let response: ShopStatus = try await post("session/check")
        return response.addresses
    }

    func requestSMS(_ phone: String) async throws {
        let _: Empty = try await post("login/request", ["phone": phone])
    }

    func confirmSMS(_ phone: String, code: String) async throws {
        let _: Empty = try await post("login/confirm", ["phone": phone, "code": code])
    }

    func options(_ item: Ingredient, in recipe: Recipe, scale: Double, allergies: [String]) async throws -> Options {
        try await post("products/options", [
            "name": item.name, "unit": item.unit, "amount": item.amount * scale,
            "recipeTitle": recipe.title, "allergies": allergies
        ])
    }

    func cart(address: Int) async throws -> StoreCart {
        try await post("cart/get", ["addressId": address])
    }

    func add(_ product: ProductOption, quantity: Int, address: Int) async throws {
        let _: Empty = try await post("cart/add", [
            "addressId": address, "productId": product.id, product.isKilogram ? "grams" : "count": quantity
        ])
    }

    func remove(_ product: Int, address: Int) async throws -> StoreCart {
        try await post("cart/remove", ["addressId": address, "productId": product])
    }

    func resetStore() async {
        let previous = token
        openingSession?.cancel()
        openingSession = nil
        token = nil
        Keychain.set(nil, for: sessionKey)
        if let previous {
            let _: Empty? = try? await perform("session/end", data: Data("{}".utf8), token: previous, timeout: 8)
        }
    }

    private func getToken() async throws -> String {
        if let token { return token }
        if let openingSession { return try await openingSession.value }
        let task = Task {
            var request = URLRequest(url: Self.base.appending(path: "session"))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("{}".utf8)
            let result = try await HTTP.send(request)
            try Task.checkCancellation()
            return try JSONDecoder().decode(MobileSession.self, from: result).token
        }
        openingSession = task
        defer { openingSession = nil }
        let value = try await task.value
        token = value
        Keychain.set(value, for: sessionKey)
        return value
    }

    private func post<T: Decodable>(_ path: String, _ body: [String: Any] = [:]) async throws -> T {
        try await send(path, data: JSONSerialization.data(withJSONObject: body))
    }

    private func send<T: Decodable>(_ path: String, data: Data) async throws -> T {
        let usedToken = try await getToken()
        do {
            return try await perform(path, data: data, token: usedToken)
        } catch let error as ServiceError where error.code == "mobile_session_expired" {
            if token == usedToken {
                token = nil
                Keychain.set(nil, for: sessionKey)
            }
            return try await perform(path, data: data, token: getToken())
        }
    }

    private func perform<T: Decodable>(_ path: String, data: Data, token: String, timeout: TimeInterval = 70) async throws -> T {
        var request = URLRequest(url: Self.base.appending(path: path))
        request.timeoutInterval = timeout
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(token, forHTTPHeaderField: "X-Soupasta-Session")
        request.httpBody = data
        return try JSONDecoder().decode(T.self, from: await HTTP.send(request))
    }
}

struct Empty: Decodable {}

struct FirebaseClient {
    struct Account: Decodable {
        let localId: String
        let email: String
        let emailVerified: Bool
    }

    struct Session {
        let account: Account
        let idToken: String
        let refreshToken: String
        let expiresAt: Date
    }

    private struct Config: Decodable { let apiKey: String; let projectId: String }
    private struct LoginResult: Decodable { let idToken: String; let refreshToken: String; let expiresIn: String }
    private struct RefreshResult: Decodable {
        let id_token: String
        let refresh_token: String
        let expires_in: String
    }
    private struct AccountLookup: Decodable { let users: [Account] }
    private struct Document: Codable {
        struct Value: Codable { let stringValue: String }
        let fields: [String: Value]
    }
    private struct Page: Decodable { let documents: [Document]?; let nextPageToken: String? }

    private var config: Config? {
        guard let file = Bundle.main.url(forResource: "firebase-public", withExtension: "json"),
              let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Config.self, from: data)
    }

    func signIn(email: String, password: String, register: Bool) async throws -> Session {
        let method = register ? "signUp" : "signInWithPassword"
        let value: LoginResult = try await identity(method, [
            "email": email, "password": password, "returnSecureToken": true
        ])
        return try await session(value.idToken, refresh: value.refreshToken, expires: value.expiresIn)
    }

    func refresh(_ refreshToken: String) async throws -> Session {
        guard let config else { throw ServiceError(message: "Вход в SouPasta временно недоступен.") }
        var url = URLComponents(string: "https://securetoken.googleapis.com/v1/token")!
        url.queryItems = [URLQueryItem(name: "key", value: config.apiKey)]
        var body = URLComponents()
        body.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token"), URLQueryItem(name: "refresh_token", value: refreshToken)]
        var request = URLRequest(url: url.url!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let value = try JSONDecoder().decode(RefreshResult.self, from: await HTTP.send(request))
        return try await session(value.id_token, refresh: value.refresh_token, expires: value.expires_in)
    }

    func sendVerification(_ session: Session) async throws {
        let _: Empty = try await identity("sendOobCode", ["requestType": "VERIFY_EMAIL", "idToken": session.idToken])
    }

    func resetPassword(_ email: String) async throws {
        do {
            let _: Empty = try await identity("sendOobCode", ["requestType": "PASSWORD_RESET", "email": email])
        } catch let error as ServiceError where error.code == "EMAIL_NOT_FOUND" {}
    }

    func readHistory(_ session: Session) async throws -> [HistoryEntry] {
        var history: [HistoryEntry] = []
        var cursor: String?
        repeat {
            let base = try historyURL(session)
            var url = URLComponents(url: base, resolvingAgainstBaseURL: false)!
            url.queryItems = [URLQueryItem(name: "pageSize", value: "100")]
            if let cursor { url.queryItems?.append(URLQueryItem(name: "pageToken", value: cursor)) }
            var request = URLRequest(url: url.url!)
            request.setValue("Bearer \(session.idToken)", forHTTPHeaderField: "Authorization")
            let page = try JSONDecoder().decode(Page.self, from: await HTTP.send(request))
            history += (page.documents ?? []).compactMap { document in
                guard let payload = document.fields["payload"]?.stringValue else { return nil }
                return try? JSONDecoder().decode(HistoryEntry.self, from: Data(payload.utf8))
            }
            cursor = page.nextPageToken
        } while cursor != nil && cursor != ""
        return history
    }

    func saveHistory(_ entry: HistoryEntry, session: Session) async throws {
        var request = URLRequest(url: try historyURL(session).appending(path: entry.id))
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(session.idToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload = String(decoding: try JSONEncoder().encode(entry), as: UTF8.self)
        request.httpBody = try JSONEncoder().encode(Document(fields: ["payload": Document.Value(stringValue: payload)]))
        _ = try await HTTP.send(request)
    }

    private func historyURL(_ session: Session) throws -> URL {
        guard let config else { throw ServiceError(message: "История временно недоступна.") }
        return URL(string: "https://firestore.googleapis.com/v1/projects")!
            .appending(path: config.projectId).appending(path: "databases/(default)/documents/users")
            .appending(component: session.account.localId).appending(component: "recipeHistory")
    }

    private func session(_ token: String, refresh: String, expires: String) async throws -> Session {
        let lookup: AccountLookup = try await identity("lookup", ["idToken": token])
        guard let account = lookup.users.first else { throw ServiceError(message: "Сессия аккаунта завершилась.") }
        return Session(account: account, idToken: token, refreshToken: refresh,
                       expiresAt: Date().addingTimeInterval(Double(expires) ?? 3600))
    }

    private func identity<T: Decodable>(_ method: String, _ body: [String: Any]) async throws -> T {
        guard let config else { throw ServiceError(message: "Вход в SouPasta временно недоступен.") }
        var url = URLComponents(string: "https://identitytoolkit.googleapis.com/v1/accounts:\(method)")!
        url.queryItems = [URLQueryItem(name: "key", value: config.apiKey)]
        var request = URLRequest(url: url.url!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("ru", forHTTPHeaderField: "X-Firebase-Locale")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try JSONDecoder().decode(T.self, from: await HTTP.send(request))
    }
}
