import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    private let api = SouPastaAPI()
    private let firebase = FirebaseClient()
    private let defaults = UserDefaults.standard
    private let refreshKey = "soupasta-account-refresh"
    private var session: FirebaseClient.Session?
    private var restoring = false
    private var syncing = false

    var settings = RecipeSettings()
    var history: [HistoryEntry] = []
    var favorites: [Recipe] = []
    var account: FirebaseClient.Account? { session?.account }
    var historyNote = ""
    var isGenerating = false

    var addresses: [StoreAddress] = []
    var addressID: Int?
    var cart: StoreCart?
    var storeConnected = false
    var storeBusy = false

    private var owner: String { account?.localId ?? "guest" }

    init() {
        settings = read("recipe-settings") ?? RecipeSettings()
        history = read("history-guest") ?? []
        favorites = read("favorites-guest") ?? []
    }

    func restore() async {
        guard !restoring else { return }
        restoring = true
        defer { restoring = false }
        if let token = Keychain.string(refreshKey), session == nil {
            do {
                let current = try await firebase.refresh(token)
                if Keychain.string(refreshKey) == token, session == nil { accept(current) }
            } catch let error as ServiceError {
                if ["INVALID_REFRESH_TOKEN", "TOKEN_EXPIRED", "USER_NOT_FOUND", "USER_DISABLED"].contains(error.code) {
                    if Keychain.string(refreshKey) == token { Keychain.set(nil, for: refreshKey) }
                }
            } catch {}
        }
        if session != nil { await syncHistory() }
        if defaults.bool(forKey: "store-previously-connected"), !storeConnected, !storeBusy {
            try? await reconnectStore()
        }
    }

    func saveSettings(_ value: RecipeSettings) {
        settings = value
        write(value, "recipe-settings")
    }

    func generate(_ request: RecipeRequest) async throws -> [Recipe] {
        guard !isGenerating else { return [] }
        isGenerating = true
        defer { isGenerating = false }
        let originatingOwner = owner
        let values = try await api.recipes(request, settings: settings)
        guard !values.isEmpty else { return [] }

        let id = UUID().uuidString.lowercased()
        let recipes = values.enumerated().map { index, value in
            var result = value
            result.historyID = "generated-\(id)-\(index)"
            result.art = "linear-gradient(135deg,#f6d697,#f5b98d)"
            result.source = "rusapix"
            result.ingredients = result.ingredients.map {
                var ingredient = $0
                ingredient.key = ingredient.key ?? ingredient.name.lowercased()
                return ingredient
            }
            return result
        }
        let entry = HistoryEntry(id: id, createdAt: Date().timeIntervalSince1970 * 1000, request: request, recipes: recipes)
        var stored: [HistoryEntry] = read("history-\(originatingOwner)") ?? []
        stored.insert(entry, at: 0)
        write(stored, "history-\(originatingOwner)")
        if originatingOwner != "guest" {
            var pending: [HistoryEntry] = read("pending-\(originatingOwner)") ?? []
            pending.append(entry)
            write(pending, "pending-\(originatingOwner)")
        }
        if owner == originatingOwner {
            history = stored
            if account?.emailVerified == true {
                Task { await syncHistory() }
            }
        }
        return recipes
    }

    func toggleFavorite(_ recipe: Recipe) {
        if isFavorite(recipe) { favorites.removeAll { $0.id == recipe.id } }
        else { favorites.insert(recipe, at: 0) }
        write(favorites, "favorites-\(owner)")
    }

    func isFavorite(_ recipe: Recipe) -> Bool { favorites.contains { $0.id == recipe.id } }

    func signIn(email: String, password: String, register: Bool) async throws {
        let current = try await firebase.signIn(email: email, password: password, register: register)
        accept(current)
        if register { try await firebase.sendVerification(current) }
        await syncHistory()
    }

    func resetPassword(email: String) async throws {
        try await firebase.resetPassword(email)
    }

    func sendVerification() async throws {
        if let current = try await validSession() { try await firebase.sendVerification(current) }
    }

    func recheckVerification() async throws -> Bool {
        guard let current = try await validSession(forceRefresh: true) else { return false }
        if current.account.emailVerified { await syncHistory() }
        return current.account.emailVerified
    }

    func signOut() {
        session = nil
        Keychain.set(nil, for: refreshKey)
        loadLocalHistory()
    }

    func syncHistory() async {
        guard !syncing, let account, account.emailVerified else { return }
        syncing = true
        historyNote = "Синхронизирую историю…"
        let id = account.localId
        defer { syncing = false }
        do {
            guard let current = try await validSession(), current.account.localId == id else { return }
            let remote = try await firebase.readHistory(current)
            guard owner == id else { return }
            let remoteIDs = Set(remote.map(\.id))
            let pending: [HistoryEntry] = read("pending-\(id)") ?? []
            var written = remoteIDs
            for entry in pending where owner == id && !written.contains(entry.id) {
                try await firebase.saveHistory(entry, session: current)
                written.insert(entry.id)
            }
            guard owner == id else { return }
            var localPending: [HistoryEntry] = read("pending-\(id)") ?? []
            localPending.removeAll { written.contains($0.id) }
            write(localPending, "pending-\(id)")
            for entry in remote where !history.contains(where: { $0.id == entry.id }) { history.append(entry) }
            history.sort { $0.createdAt > $1.createdAt }
            write(history, "history-\(id)")
            historyNote = localPending.isEmpty ? "История синхронизирована" : "Новые рецепты ждут синхронизации"
        } catch {
            if owner == id { historyNote = "История на iPhone доступна. Потяни вниз, чтобы повторить синхронизацию." }
        }
    }

    func requestSMS(_ phone: String) async throws { try await api.requestSMS(phone) }

    func confirmSMS(_ phone: String, code: String) async throws {
        try await api.confirmSMS(phone, code: code)
        try await reconnectStore()
    }

    func reconnectStore() async throws {
        guard !storeBusy else { return }
        storeBusy = true
        defer { storeBusy = false }
        do {
            addresses = try await api.addresses()
            storeConnected = true
            defaults.set(true, forKey: "store-previously-connected")
            if !addresses.contains(where: { $0.id == addressID }) {
                addressID = addresses.first(where: { $0.isDefault == true })?.id ?? addresses.first?.id
            }
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func disconnectStore() async {
        await api.resetStore()
        clearStoreState()
    }

    func refreshCart() async throws {
        guard storeConnected, let id = addressID else { return }
        do {
            let updated = try await api.cart(address: id)
            if storeConnected, id == addressID { cart = updated }
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func choices(_ item: Ingredient, recipe: Recipe, servings: Int) async throws -> SouPastaAPI.Options {
        do {
            return try await api.options(item, in: recipe, scale: Double(servings) / Double(max(1, recipe.servings)),
                                         allergies: settings.kitchen.allergies)
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func add(_ product: ProductOption, quantity: Int) async throws {
        guard storeConnected, let addressID else {
            throw ServiceError(message: "Сначала выбери адрес доставки в корзине.")
        }
        do {
            try await api.add(product, quantity: quantity, address: addressID)
            cart = nil
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func remove(_ line: StoreCart.Line) async throws {
        guard let id = addressID else { return }
        do {
            let updated = try await api.remove(line.id, address: id)
            if storeConnected, id == addressID { cart = updated }
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    private func clearStoreState() {
        storeConnected = false
        defaults.removeObject(forKey: "store-previously-connected")
        addresses = []
        addressID = nil
        cart = nil
    }

    private func validSession(forceRefresh: Bool = false) async throws -> FirebaseClient.Session? {
        guard let current = session else { return nil }
        if !forceRefresh && current.expiresAt.timeIntervalSinceNow > 120 { return current }
        let updated = try await firebase.refresh(current.refreshToken)
        guard session?.account.localId == current.account.localId else { return nil }
        accept(updated)
        return updated
    }

    private func accept(_ value: FirebaseClient.Session) {
        let previous = owner
        session = value
        Keychain.set(value.refreshToken, for: refreshKey)
        if owner != previous { loadLocalHistory() }
    }

    private func loadLocalHistory() {
        history = read("history-\(owner)") ?? []
        favorites = read("favorites-\(owner)") ?? []
        historyNote = ""
    }

    private func read<T: Decodable>(_ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}
