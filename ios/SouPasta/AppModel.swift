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
    private var cartMutation = 0
    private struct StockLimit { let maximum: Int; let expires: Date }
    private var unavailable: [Int: [Int: StockLimit]] = [:]
    private(set) var adjustingCart = false

    var settings = RecipeSettings()
    var history: [HistoryEntry] = []
    var favorites: [Recipe] = []
    private(set) var ratings: [String: RecipeRating] = [:]
    var account: FirebaseClient.Account? { session?.account }
    var historyNote = ""
    var isGenerating = false

    var addresses: [StoreAddress] = []
    var addressID: Int? {
        didSet {
            if oldValue != addressID { cart = nil; loadCartAssociations() }
        }
    }
    private(set) var cartAssociations: [Int: CartAssociation] = [:]
    var cart: StoreCart?
    var storeConnected = false
    var storeBusy = false
    var storeNotice = ""
    private(set) var storeDeviceOnly = false
    var storeUsesAccount: Bool { account?.emailVerified == true && !storeDeviceOnly }

    private var owner: String { account?.localId ?? "guest" }
    var settingsOwner: String { owner }

    init() {
        settings = read("recipe-settings") ?? RecipeSettings()
        loadLocalHistory()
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
        await restoreStore()
    }

    func saveSettings(_ value: RecipeSettings) {
        settings = value
        write(value, "recipe-settings")
    }

    var readyRecipes: [Recipe] {
        guard settings.kitchen.allergies.isEmpty else { return [] }
        return Recipe.ideas.filter { recipe in
            WeeklyEngine.fits(recipe, diet: settings.kitchen.diet ?? .unrestricted) &&
            (settings.maxTime.map { recipe.time <= $0 } ?? true) &&
            settings.effectiveDiets.allSatisfy { diet in
                switch diet {
                case "vegetarian": recipe.vegetarian == true
                case "dairyFree": recipe.dairyFree == true
                case "glutenFree": recipe.glutenFree == true
                default: true
                }
            }
        }
    }

    var recommendations: [Recipe] {
        let likes = ratings.values.filter(\.liked)
        guard !likes.isEmpty else { return [] }
        return Array(readyRecipes.compactMap { recipe -> (Recipe, Int)? in
            guard ratings[recipe.ratingKey] == nil else { return nil }
            let score = likes.reduce(0) { $0 + $1.similarity(to: recipe) }
            return score > 0 ? (recipe, score) : nil
        }.sorted { $0.1 == $1.1 ? $0.0.title < $1.0.title : $0.1 > $1.1 }.prefix(3).map(\.0))
    }

    func rate(_ recipe: Recipe, liked: Bool) {
        let key = recipe.ratingKey
        ratings[key] = ratings[key]?.liked == liked ? nil : RecipeRating(recipe, liked: liked)
        write(ratings, "ratings-\(owner)")
    }

    func revise(_ recipe: Recipe, change: String, servings: Int) async throws -> Recipe? {
        var options = settings
        options.servings = min(4, max(1, servings))
        let request = RecipeRequest(kind: .dish, text: "\(recipe.title) · \(change)", pantry: [])
        let origin = owner
        let result = try await generate(request, revision: (recipe, change), options: options)
        return owner == origin ? result.first : nil
    }

    func generateMood(_ description: String, answer: String) async throws -> Recipe? {
        let text = "По настроению · " + description + (answer.isEmpty ? "" : " · " + answer)
        let request = RecipeRequest(kind: .dish, text: text, pantry: [])
        let origin = owner
        let results = try await generate(request, revision: nil, options: settings,
                                         mood: .init(description: description, answer: answer))
        return origin == owner ? results.first : nil
    }

    func generate(_ request: RecipeRequest) async throws -> [Recipe] {
        try await generate(request, revision: nil, options: settings)
    }

    private func generate(_ request: RecipeRequest, revision: (Recipe, String)?, options: RecipeSettings,
                          mood: SouPastaAPI.Mood? = nil) async throws -> [Recipe] {
        guard !isGenerating else { return [] }
        isGenerating = true
        defer { isGenerating = false }
        let originatingOwner = owner
        let terms = RecipeLanguage.terms([request.text, mood?.description ?? "", mood?.answer ?? ""] + request.pantry)
        let firstAttempt = try await api.recipes(request, settings: options, revision: revision, mood: mood)
        guard !firstAttempt.isEmpty else { return [] }
        let dietaryPreference = options.kitchen.diet ?? .unrestricted
        let suitable: (Recipe) -> Bool = {
            !$0.hasBrokenText(allowing: terms) && WeeklyEngine.fits($0, diet: dietaryPreference)
        }
        var values = firstAttempt.filter(suitable)
        if values.isEmpty {
            try Task.checkCancellation()
            guard originatingOwner == owner else { return [] }
            let retry = try await api.recipes(request, settings: options, revision: revision, mood: mood)
            values = retry.filter(suitable)
            guard !values.isEmpty else {
                let rejectedByDiet = retry.contains { !WeeklyEngine.fits($0, diet: dietaryPreference) }
                throw ServiceError(message: rejectedByDiet
                    ? "Модель не нашла вариант для диеты из «Моей кухни». Попробуй изменить запрос."
                    : "В инструкции снова появились ошибки. Попробуй чуть иначе описать блюдо.")
            }
        }

        let id = UUID().uuidString.lowercased()
        let recipes = values.enumerated().map { index, value in
            var result = value
            result.historyID = "generated-\(id)-\(index)"
            result.art = result.art ?? result.defaultGradient
            result.source = result.source ?? "rusapix"
            result.artKey = result.illustrationKey
            result.needsIllustration = result.canLoadIllustration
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

    func illustration(for recipe: Recipe) async -> Data? {
        guard recipe.canLoadIllustration else { return nil }
        return try? await api.illustration(for: recipe)
    }

    func signIn(email: String, password: String, register: Bool) async throws {
        let current = try await firebase.signIn(email: email, password: password, register: register)
        accept(current)
        if register { try await firebase.sendVerification(current) }
        await syncHistory()
        await restoreStore()
    }

    func resetPassword(email: String) async throws {
        try await firebase.resetPassword(email)
    }

    func sendVerification() async throws {
        if let current = try await validSession() { try await firebase.sendVerification(current) }
    }

    func recheckVerification() async throws -> Bool {
        guard let current = try await validSession(forceRefresh: true) else { return false }
        if current.account.emailVerified {
            await syncHistory()
            await restoreStore()
        }
        return current.account.emailVerified
    }

    func signOut() {
        session = nil
        Keychain.set(nil, for: refreshKey)
        clearStoreState()
        storeNotice = ""
        storeDeviceOnly = false
        loadLocalHistory()
        Task { await restoreStore() }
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

    private var storePreferenceKey: String {
        if owner == "guest" { return "store-previously-connected" }
        return "store-previously-connected-" + (storeUsesAccount ? "account-" : "device-") + owner
    }

    func useDeviceStore(_ deviceOnly: Bool) async {
        guard account?.emailVerified == true, storeDeviceOnly != deviceOnly, !storeBusy else { return }
        storeDeviceOnly = deviceOnly
        defaults.set(deviceOnly, forKey: "store-device-only-" + owner)
        clearStoreState()
        storeNotice = ""
        await restoreStore()
    }

    private func shopAccess() async throws -> SouPastaAPI.ShopAccess {
        let currentOwner = owner
        guard storeUsesAccount else { return .init(owner: currentOwner, bearer: nil) }
        guard let current = try await validSession(), current.account.localId == currentOwner else {
            throw CancellationError()
        }
        return .init(owner: currentOwner, bearer: current.idToken)
    }

    private func restoreStore() async {
        guard !storeConnected, !storeBusy,
              storeUsesAccount || defaults.bool(forKey: storePreferenceKey) else { return }
        do { try await reconnectStore(checkLink: true) }
        catch is CancellationError {}
        catch { storeNotice = error.localizedDescription }
    }

    func requestSMS(_ phone: String) async throws {
        try await api.requestSMS(phone, access: shopAccess())
    }

    func confirmSMS(_ phone: String, code: String) async throws {
        let access = try await shopAccess()
        try await api.confirmSMS(phone, code: code, access: access)
        guard access.owner == owner else { throw CancellationError() }
        defaults.set(true, forKey: storePreferenceKey)
        try await reconnectStore()
    }

    func reconnectStore(checkLink: Bool = true) async throws {
        guard !storeBusy else { return }
        storeBusy = true
        storeNotice = ""
        defer { storeBusy = false }
        let access = try await shopAccess()
        do {
            if checkLink, access.bearer != nil {
                let link = try await api.linkStatus(access: access)
                guard access.owner == owner else { throw CancellationError() }
                if !link.linked { return }
                if link.expired {
                    throw ServiceError(message: "Yerevan City завершил сохранённую сессию. Подтверди номер по SMS.", status: 401)
                }
            }
            let updated = try await api.addresses(access: access)
            guard access.owner == owner else { throw CancellationError() }
            addresses = updated
            storeConnected = true
            defaults.set(true, forKey: storePreferenceKey)
            if !addresses.contains(where: { $0.id == addressID }) {
                addressID = addresses.first(where: { $0.isDefault == true })?.id ?? addresses.first?.id
            }
        } catch {
            if access.owner == owner && (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func disconnectStore() async throws {
        let access = try await shopAccess()
        try await api.resetStore(access: access)
        if access.owner == owner {
            defaults.removeObject(forKey: storePreferenceKey)
            clearStoreState()
            storeNotice = ""
        }
    }

    func refreshCart() async throws {
        guard storeConnected, let id = addressID else { return }
        let revision = cartMutation
        let key = cartAssociationsKey(id)
        do {
            let updated = try await api.cart(address: id, access: shopAccess())
            if storeConnected, id == addressID, revision == cartMutation, key == cartAssociationsKey(id) {
                cart = updated
                let ids = Set(updated.items.map(\.id))
                cartAssociations = cartAssociations.filter { ids.contains($0.key) }
                write(cartAssociations, key)
            }
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func choices(_ item: Ingredient, recipe: Recipe, servings: Int) async throws -> SouPastaAPI.Options {
        let address = addressID
        do {
            let result = try await api.options(item, in: recipe, scale: Double(servings) / Double(max(1, recipe.servings)),
                                               allergies: settings.kitchen.allergies, address: address, access: shopAccess())
            let products = result.products.filter { product in
                if let available = product.available, available < product.quantity { return false }
                return address.map { !isUnavailable(product, address: $0) } ?? true
            }
            return .init(products: products,
                         hint: products.isEmpty && !result.products.isEmpty ? "Магазин не подтвердил наличие по этому адресу." : result.hint)
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func isUnavailable(_ product: ProductOption, address: Int) -> Bool {
        guard let limit = unavailable[address]?[product.id], limit.expires > Date() else { return false }
        return product.quantity > limit.maximum
    }

    func add(_ product: ProductOption, quantity: Int, address: Int, recipe: Recipe) async throws {
        guard storeConnected, addressID == address else {
            throw ServiceError(message: "Адрес изменился. Выбери товары для нового адреса.")
        }
        let key = cartAssociationsKey(address)
        do {
            try await api.add(product, quantity: quantity, address: address, access: shopAccess())
            guard key == cartAssociationsKey(address), storeConnected else { return }
            var stored: [Int: CartAssociation] = read(key) ?? [:]
            var item = stored[product.id] ?? CartAssociation(photo: nil, recipes: [])
            item.photo = product.photo ?? item.photo
            if product.isKilogram {
                item.minimumWeight = product.minimum
                item.weightStep = product.step
            }
            if !item.recipes.contains(where: { $0.id == recipe.id }) { item.recipes.append(CartRecipe(recipe)) }
            stored[product.id] = item
            write(stored, key)
            cartMutation += 1
            if addressID == address {
                cartAssociations = stored
                cart = nil
            }
        } catch {
            if let failure = error as? ServiceError {
                if failure.status == 401 { clearStoreState() }
                if failure.status == 409, key == cartAssociationsKey(address), storeConnected {
                    let reported = product.isKilogram ? failure.availableWeight : failure.availableCount
                    let maximum = min(quantity - 1, max(0, reported ?? (quantity - 1)))
                    unavailable[address, default: [:]][product.id] = StockLimit(maximum: maximum, expires: Date().addingTimeInterval(600))
                }
            }
            throw error
        }
    }

    func nextQuantity(_ line: StoreCart.Line, change: Int) -> Int? {
        let association = cartAssociations[line.id]
        let minimum = line.isKilogram ? max(1, association?.minimumWeight ?? line.minimumWeight ?? 100) : 1
        let step = line.isKilogram ? max(1, association?.weightStep ?? line.weightStep ?? 50) : 1
        if change < 0 { return line.quantity <= minimum ? 0 : max(minimum, line.quantity - step) }
        let next = max(minimum, line.quantity + step)
        if let available = line.available, next > available { return nil }
        return next
    }

    func adjustQuantity(_ line: StoreCart.Line, change: Int) async throws {
        guard !adjustingCart, storeConnected, let address = addressID,
              let current = cart?.items.first(where: { $0.id == line.id }),
              let quantity = nextQuantity(current, change: change) else { return }
        let key = cartAssociationsKey(address)
        adjustingCart = true
        defer { adjustingCart = false }
        if quantity == 0 {
            try await remove(current)
            return
        }
        do {
            let updated = try await api.updateQuantity(current, quantity: quantity, address: address, access: shopAccess())
            guard storeConnected, addressID == address, key == cartAssociationsKey(address) else { return }
            cartMutation += 1
            if let updated { cart = updated }
            else { try await refreshCart() }
        } catch let error as ServiceError {
            if error.status == 401 { clearStoreState() }
            if error.status == 409, storeConnected, addressID == address, key == cartAssociationsKey(address) {
                if error.code == "legacy_store_unavailable" {
                    // Older servers remove a line when an increase exceeds stock.
                    try? await api.setQuantity(line.id, weighted: current.isKilogram, quantity: current.quantity, address: address, access: shopAccess())
                }
                cartMutation += 1
                try? await refreshCart()
            }
            throw error
        }
    }

    func remove(_ line: StoreCart.Line) async throws {
        guard storeConnected, let id = addressID else { return }
        let key = cartAssociationsKey(id)
        do {
            let updated = try await api.remove(line.id, address: id, access: shopAccess())
            guard key == cartAssociationsKey(id), storeConnected else { return }
            var stored: [Int: CartAssociation] = read(key) ?? [:]
            stored.removeValue(forKey: line.id)
            write(stored, key)
            cartMutation += 1
            if id == addressID { cart = updated; cartAssociations = stored }
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func cartRecipe(_ id: String) -> Recipe? {
        Recipe.ideas.first { $0.id == id } ?? favorites.first { $0.id == id }
            ?? history.lazy.flatMap(\.recipes).first { $0.id == id }
    }

    private func cartAssociationsKey(_ address: Int) -> String { "cart-recipes-\(owner)-\(address)" }

    private func loadCartAssociations() {
        cartAssociations = addressID.flatMap { read(cartAssociationsKey($0)) } ?? [:]
    }

    private func clearStoreState() {
        unavailable = [:]
        storeConnected = false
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
        let wasVerified = account?.emailVerified == true
        session = value
        Keychain.set(value.refreshToken, for: refreshKey)
        if owner != previous || wasVerified != value.account.emailVerified {
            clearStoreState()
            storeNotice = ""
            storeDeviceOnly = defaults.bool(forKey: "store-device-only-" + owner)
        }
        if owner != previous { loadLocalHistory() }
    }

    private func loadLocalHistory() {
        history = read("history-\(owner)") ?? []
        favorites = read("favorites-\(owner)") ?? []
        ratings = read("ratings-\(owner)") ?? [:]
        loadCartAssociations()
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
