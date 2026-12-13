import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    private let api = SouPastaAPI()
    private let firebase = FirebaseClient()
    @ObservationIgnored private let dishImages: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString,NSData>()
        cache.countLimit = 100
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
    @ObservationIgnored private var dishImageTasks: [String: Task<Data?, Never>] = [:]
    @ObservationIgnored private var dishImageFailures: [String: Date] = [:]
    @ObservationIgnored private var dishImageRetryAt = Date.distantPast
    private let defaults = UserDefaults.standard
    private let refreshKey = "soupasta-account-refresh"
    private var session: FirebaseClient.Session?
    private var restoring = false
    private var syncing = false
    private var cartMutation = 0
    private struct StockLimit { let maximum: Int; let expires: Date }
    private var unavailable: [StoreID: [StoreID: StockLimit]] = [:]
    private(set) var adjustingCart = false

    var settings = RecipeSettings()
    var history: [HistoryEntry] = []
    var favorites: [Recipe] = []
    private(set) var savedWeeklyMenus: [SavedWeeklyMenu] = []
    private(set) var ratings: [String: RecipeRating] = [:]
    var account: FirebaseClient.Account? { session?.account }
    var historyNote = ""
    var isGenerating = false
    private(set) var generationCompletionCount = 0

    /// The supermarket chosen for product search and the cart; Yerevan City until changed.
    private(set) var shop: Shop
    /// A masked account the store login is saved under, such as the Zovq email.
    private(set) var storeAccountHint = ""
    var addresses: [StoreAddress] = []
    var addressID: StoreID? {
        didSet {
            if oldValue != addressID { cart = nil; loadCartAssociations() }
        }
    }
    private(set) var cartAssociations: [StoreID: CartAssociation] = [:]
    private(set) var cartRecipeReminders: [String: CartRecipeReminder] = [:]
    var cart: StoreCart?
    var storeConnected = false
    var storeBusy = false
    var storeNotice = ""
    private(set) var storeDeviceOnly = false
    var storeUsesAccount: Bool { account?.emailVerified == true && !storeDeviceOnly }

    private var owner: String { account?.localId ?? "guest" }
    var settingsOwner: String { owner }

    init() {
        shop = UserDefaults.standard.string(forKey: "store-shop").flatMap(Shop.init(rawValue:)) ?? .yerevanCity
        settings = read("recipe-settings") ?? RecipeSettings()
        loadLocalHistory()
    }

    func restore() async {
        guard !restoring else { return }
        restoring = true
        defer { restoring = false }
        let api = self.api
        Task.detached(priority: .userInitiated) { await api.wakeServer() }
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
        // The store does not depend on recipe history, so it no longer waits for the history sync.
        async let history: Void = syncHistoryIfSignedIn()
        await restoreStore()
        await history
    }

    private func syncHistoryIfSignedIn() async {
        if session != nil { await syncHistory() }
    }

    /// Called when the app comes back to the foreground: wakes the server if it fell asleep meanwhile.
    func wakeServer() {
        let api = self.api
        Task.detached(priority: .utility) { await api.wakeServer() }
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

    func weeklyRecipeCandidates(_ settings: WeekSettings) async -> [Recipe] {
        let requests = WeeklyEngine.requests(settings, kitchen: self.settings.kitchen, ratings: ratings)
        var options = RecipeSettings()
        options.servings = 1
        options.kitchen = self.settings.kitchen
        options.kitchen.allergies += settings.avoid.split(whereSeparator: { ",;\n".contains($0) })
            .map { String($0).trimmed }.filter { !$0.isEmpty }
        options.recipeVibe.budget = .economy
        let generationOptions = options
        let api = self.api
        return await withTaskGroup(of: (Int, Recipe?).self) { group in
            for (index, request) in requests.enumerated() {
                group.addTask {
                    var options = generationOptions
                    options.maxTime = request.maxTime
                    let input = RecipeRequest(kind: .dish, text: request.dish, pantry: [])
                    guard var recipe = (try? await api.recipes(input, settings: options))?.first,
                          !recipe.hasBrokenText(allowing: RecipeLanguage.terms([request.dish])) else { return (index, nil) }
                    recipe.source = recipe.source ?? "rusapix"
                    recipe.artKey = recipe.illustrationKey
                    return (index, recipe)
                }
            }
            var results: [(Int, Recipe)] = []
            for await (index, recipe) in group {
                if let recipe { results.append((index, recipe)) }
            }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    func revise(_ recipe: Recipe, change: String, servings: Int) async throws -> Recipe? {
        var options = settings
        options.servings = min(4, max(1, servings))
        let request = RecipeRequest(kind: .dish, text: "\(recipe.title) · \(change)", pantry: [])
        let origin = owner
        let result = try await generate(request, revision: (recipe, change), options: options)
        return owner == origin ? result.first : nil
    }

    /// The original recipe followed by every refined variant made from it, oldest first.
    func versions(of recipe: Recipe) -> [Recipe] {
        let rootID = recipe.revisionOf ?? recipe.id
        let revisions = history
            .flatMap { entry in entry.recipes.map { (entry.createdAt, $0) } }
            .filter { $0.1.revisionOf == rootID }
            .sorted { $0.0 < $1.0 }
            .map(\.1)
        guard !revisions.isEmpty else { return [] }
        let root = history.lazy.flatMap(\.recipes).first { $0.id == rootID }
            ?? Recipe.ideas.first { $0.id == rootID }
            ?? favorites.first { $0.id == rootID }
        return (root.map { [$0] } ?? []) + revisions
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

        return remember(values, request: request, revision: revision, owner: originatingOwner)
    }

    /// Adds the user's own recipe (from a link or pasted text) to their history.
    func importRecipe(url: String?, text: String?, servings: Int) async throws -> Recipe? {
        guard !isGenerating else { return nil }
        isGenerating = true
        defer { isGenerating = false }
        let originatingOwner = owner
        var recipe = try await api.importRecipe(url: url, text: text, servings: servings)
        recipe.source = "own"
        guard originatingOwner == owner else { return nil }
        let request = RecipeRequest(kind: .dish, text: "Мой рецепт · " + recipe.title, pantry: [])
        return remember([recipe], request: request, revision: nil, owner: originatingOwner).first
    }

    private func remember(_ values: [Recipe], request: RecipeRequest, revision: (Recipe, String)?, owner originatingOwner: String) -> [Recipe] {
        let id = UUID().uuidString.lowercased()
        let recipes = values.enumerated().map { index, value in
            var result = value
            result.historyID = "generated-\(id)-\(index)"
            result.art = result.art ?? result.defaultGradient
            result.source = result.source ?? "rusapix"
            result.artKey = result.illustrationKey
            result.needsIllustration = result.canLoadIllustration
            if let (base, change) = revision {
                result.revisionOf = base.revisionOf ?? base.id
                result.revisionNote = change
            }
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
            if !Task.isCancelled { generationDidComplete() }
            if account?.emailVerified == true {
                Task { await syncHistory() }
            }
        }
        return recipes
    }

    func generationDidComplete() {
        generationCompletionCount += 1
    }

    func toggleFavorite(_ recipe: Recipe) {
        if isFavorite(recipe) { favorites.removeAll { $0.id == recipe.id } }
        else { favorites.insert(recipe, at: 0) }
        write(favorites, "favorites-\(owner)")
    }

    func isFavorite(_ recipe: Recipe) -> Bool { favorites.contains { $0.id == recipe.id } }

    func saveWeeklyMenu(_ plan: WeeklyPlan) -> UUID {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(plan),
           let existing = savedWeeklyMenus.first(where: { (try? encoder.encode($0.plan)) == data }) {
            return existing.id
        }
        let saved = SavedWeeklyMenu(id: UUID(), createdAt: Date(), plan: plan)
        savedWeeklyMenus.insert(saved, at: 0)
        write(savedWeeklyMenus, "weekly-menus-\(owner)")
        return saved.id
    }

    func removeWeeklyMenu(_ id: UUID) {
        savedWeeklyMenus.removeAll { $0.id == id }
        write(savedWeeklyMenus, "weekly-menus-\(owner)")
    }

    func illustration(for recipe: Recipe) async -> Data? {
        guard recipe.canLoadIllustration else { return nil }
        let key = recipe.title.lowercased().replacingOccurrences(of: "ё", with: "е").trimmed
        while !Task.isCancelled {
            if let image = dishImages.object(forKey: key as NSString) { return image as Data }
            if let pending = dishImageTasks[key] { return await pending.value }
            guard Date() >= dishImageRetryAt, Date() >= (dishImageFailures[key] ?? .distantPast) else { return nil }
            if dishImageTasks.count >= 2, let pending = dishImageTasks.values.first {
                _ = await pending.value
                continue
            }
            let task = Task<Data?, Never> {
                defer { dishImageTasks[key] = nil }
                do {
                    if let original = try await api.illustration(for: recipe),
                       let image = await Task.detached(priority: .utility, operation: { DishCutout.png(original) }).value {
                        dishImages.setObject(image as NSData, forKey: key as NSString, cost: image.count)
                        dishImageFailures[key] = nil
                        return image
                    }
                } catch let error as ServiceError where error.status == 429 {
                    dishImageRetryAt = Date().addingTimeInterval(60)
                } catch { }
                dishImageFailures[key] = Date().addingTimeInterval(60)
                return nil
            }
            dishImageTasks[key] = task
            return await task.value
        }
        return nil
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

    /// Keys saved before Zovq existed belong to Yerevan City and keep their names.
    private var shopKeyPrefix: String { shop == .yerevanCity ? "" : shop.rawValue + "-" }

    private var storePreferenceKey: String {
        if owner == "guest" { return shopKeyPrefix + "store-previously-connected" }
        return shopKeyPrefix + "store-previously-connected-" + (storeUsesAccount ? "account-" : "device-") + owner
    }

    /// Whether a store answer still belongs to the account and the shop now on screen.
    private func isCurrent(_ access: SouPastaAPI.ShopAccess) -> Bool {
        access.owner == owner && access.shop == shop
    }

    func selectShop(_ value: Shop) async {
        guard value != shop, !storeBusy, !adjustingCart else { return }
        shop = value
        defaults.set(value.rawValue, forKey: "store-shop")
        clearStoreState()
        storeNotice = ""
        await restoreStore()
    }

    /// The app moved between the public and the local server: the store login belongs to the old one.
    func serverChanged() async {
        clearStoreState()
        storeNotice = ""
        await restoreStore()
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
        let currentShop = shop
        guard storeUsesAccount else { return .init(owner: currentOwner, bearer: nil, shop: currentShop) }
        guard let current = try await validSession(), current.account.localId == currentOwner, currentShop == shop else {
            throw CancellationError()
        }
        return .init(owner: currentOwner, bearer: current.idToken, shop: currentShop)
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
        guard isCurrent(access) else { throw CancellationError() }
        defaults.set(true, forKey: storePreferenceKey)
        try await reconnectStore()
    }

    func confirmPassword(email: String, password: String, remember: Bool) async throws {
        let access = try await shopAccess()
        try await api.confirmPassword(email: email, password: password, remember: remember, access: access)
        guard isCurrent(access) else { throw CancellationError() }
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
                guard isCurrent(access) else { throw CancellationError() }
                storeAccountHint = link.accountHint ?? ""
                if !link.linked && link.connected != true { return }
                if link.expired {
                    throw ServiceError(message: "Yerevan City завершил сохранённую сессию. Подтверди номер по SMS.", status: 401)
                }
            }
            let updated = try await api.addresses(access: access)
            guard isCurrent(access) else { throw CancellationError() }
            addresses = updated
            storeConnected = true
            defaults.set(true, forKey: storePreferenceKey)
            if !addresses.contains(where: { $0.id == addressID }) {
                addressID = addresses.first(where: { $0.isDefault == true })?.id ?? addresses.first?.id
            }
        } catch {
            if isCurrent(access) && (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func disconnectStore() async throws {
        let access = try await shopAccess()
        try await api.resetStore(access: access)
        if isCurrent(access) {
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
                for line in updated.items { cartAssociations[line.id]?.reconcile(quantity: line.quantity) }
                write(cartAssociations, key)
            }
        } catch {
            if (error as? ServiceError)?.status == 401 { clearStoreState() }
            throw error
        }
    }

    func choices(_ item: Ingredient, title: String, scale: Double) async throws -> SouPastaAPI.Options {
        let address = addressID
        do {
            let result = try await api.options(item, title: title, scale: scale,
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

    func isUnavailable(_ product: ProductOption, address: StoreID) -> Bool {
        guard let limit = unavailable[address]?[product.id], limit.expires > Date() else { return false }
        return product.quantity > limit.maximum
    }

    func add(_ product: ProductOption, quantity: Int, address: StoreID, source: CartRecipe, ingredient: Int? = nil,
             ingredientName: String? = nil) async throws {
        guard storeConnected, addressID == address else {
            throw ServiceError(message: "Адрес изменился. Выбери товары для нового адреса.")
        }
        guard !adjustingCart else { throw ServiceError(message: "Корзина обновляется. Попробуй ещё раз.") }
        adjustingCart = true
        defer { adjustingCart = false }
        let key = cartAssociationsKey(address)
        do {
            let access = try await shopAccess()
            let current = try await api.cart(address: address, access: access)
            guard key == cartAssociationsKey(address), addressID == address, storeConnected else { throw CancellationError() }
            let existing = current.items.first { $0.id == product.id }
            let previous = existing?.quantity ?? 0
            var stored: [StoreID: CartAssociation] = read(key) ?? [:]
            var item = existing.flatMap { stored[$0.id] } ?? CartAssociation(photo: nil, recipes: [])
            item.reconcile(quantity: previous)
            var amounts = item.recipeAmounts ?? [:]
            if item.recipeAmounts == nil, item.recipes.count == 1, let old = item.recipes.first {
                amounts[old.id] = previous
            }
            // The store API sets an absolute quantity. Retain amounts already in the cart.
            let updated: StoreCart?
            if let existing, previous > 0 {
                let combined = previous + quantity
                let ordered = product.orderQuantity(combined)
                guard ordered >= combined else { throw ServiceError(message: "По этому адресу доступно меньше товара.", status: 409) }
                do { updated = try await api.updateQuantity(existing, quantity: ordered, address: address, access: access) }
                catch let error as ServiceError where error.code == "legacy_store_unavailable" {
                    try? await api.setQuantity(existing.id, weighted: existing.isKilogram, quantity: previous, address: address, access: access)
                    throw error
                }
            } else {
                try await api.add(product, quantity: quantity, address: address, access: access)
                updated = nil
            }
            item.photo = product.photo ?? item.photo
            if product.isKilogram {
                item.minimumWeight = product.minimum
                item.weightStep = product.step
            }
            if !item.recipes.contains(where: { $0.id == source.id }) { item.recipes.append(source) }
            amounts[source.id, default: 0] += quantity
            item.recipeAmounts = amounts
            if let ingredient {
                var ingredients = item.ingredientIDs ?? [:]
                if ingredients[source.id]?.contains(ingredient) != true {
                    ingredients[source.id, default: []].append(ingredient)
                }
                item.ingredientIDs = ingredients
            }
            if let ingredientName {
                var names = item.ingredientNames ?? [:]
                let key = CartAssociation.ingredientKey(ingredientName)
                if names[source.id]?.contains(key) != true { names[source.id, default: []].append(key) }
                item.ingredientNames = names
            }
            stored[product.id] = item
            write(stored, key)
            cartMutation += 1
            if key == cartAssociationsKey(address), storeConnected, addressID == address {
                cartAssociations = stored
                cart = updated
                if updated == nil { try? await refreshCart() }
            } else {
                throw CancellationError()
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

    private func requestedCartQuantity(_ line: StoreCart.Line, change: Int, recipe: CartRecipe?) -> (total: Int, assigned: Int)? {
        let association = cartAssociations[line.id]
        let minimum = line.isKilogram ? max(1, association?.minimumWeight ?? line.minimumWeight ?? 100) : 1
        let step = line.isKilogram ? max(1, association?.weightStep ?? line.weightStep ?? 50) : 1
        let assigned = recipe.flatMap { association?.attributedQuantity(to: $0, quantity: line.quantity) } ?? line.quantity
        if change < 0 {
            guard assigned > 0 else { return nil }
            let newAssigned = assigned <= minimum ? 0 : max(minimum, assigned - step)
            let newTotal = line.quantity - assigned + newAssigned
            return (newTotal == 0 ? 0 : max(minimum, newTotal), newAssigned)
        }
        let next = max(minimum, line.quantity + step)
        if let available = line.available, next > available { return nil }
        return (next, assigned + next - line.quantity)
    }

    func nextQuantity(_ line: StoreCart.Line, change: Int, recipe: CartRecipe? = nil) -> Int? {
        requestedCartQuantity(line, change: change, recipe: recipe)?.total
    }

    func adjustQuantity(_ line: StoreCart.Line, change: Int, recipe: CartRecipe? = nil) async throws {
        guard !adjustingCart, storeConnected, let address = addressID,
              let current = cart?.items.first(where: { $0.id == line.id }),
              let request = requestedCartQuantity(current, change: change, recipe: recipe) else { return }
        let quantity = request.total
        let key = cartAssociationsKey(address)
        adjustingCart = true
        defer { adjustingCart = false }
        if quantity == 0 {
            try await remove(current)
            return
        }
        do {
            let updated = quantity == current.quantity ? cart
                : try await api.updateQuantity(current, quantity: quantity, address: address, access: shopAccess())
            guard storeConnected, addressID == address, key == cartAssociationsKey(address) else { return }
            cartMutation += 1
            if let recipe, cartAssociations[line.id]?.recipeAmounts != nil {
                cartAssociations[line.id]?.recipeAmounts?[recipe.id] = request.assigned
            }
            cartAssociations[line.id]?.reconcile(quantity: quantity)
            write(cartAssociations, key)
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

    func removeRecipeFromCart(_ recipe: CartRecipe) async throws {
        guard !adjustingCart, storeConnected, let address = addressID else { return }
        adjustingCart = true
        defer { adjustingCart = false }
        let key = cartAssociationsKey(address)
        do {
            let access = try await shopAccess()
            var current = try await api.cart(address: address, access: access)
            let targets = current.items.map(\.id)
            for id in targets {
                guard key == cartAssociationsKey(address), addressID == address, storeConnected else { return }
                guard let line = current.items.first(where: { $0.id == id }),
                      var association = cartAssociations[id], association.recipes.contains(where: { $0.id == recipe.id }) else { continue }
                association.reconcile(quantity: line.quantity)
                let amount = association.attributedQuantity(to: recipe, quantity: line.quantity)
                var remaining = line.quantity - amount
                if remaining > 0, line.isKilogram {
                    remaining = max(remaining, association.minimumWeight ?? line.minimumWeight ?? 100)
                }
                let updated: StoreCart?
                if remaining == 0 {
                    updated = try await api.remove(id, address: address, access: access)
                } else if remaining < line.quantity {
                    do { updated = try await api.updateQuantity(line, quantity: remaining, address: address, access: access) }
                    catch let error as ServiceError where error.code == "legacy_store_unavailable" {
                        try? await api.setQuantity(id, weighted: line.isKilogram, quantity: line.quantity, address: address, access: access)
                        throw error
                    }
                } else {
                    updated = current
                }
                var stored: [StoreID: CartAssociation] = read(key) ?? [:]
                if association.recipeAmounts == nil && association.recipes.count > 1 { association.recipeAmounts = [:] }
                association.recipes.removeAll { $0.id == recipe.id }
                association.recipeAmounts?.removeValue(forKey: recipe.id)
                association.ingredientIDs?.removeValue(forKey: recipe.id)
                association.ingredientNames?.removeValue(forKey: recipe.id)
                stored[id] = association.recipes.isEmpty ? nil : association
                write(stored, key)
                guard key == cartAssociationsKey(address), addressID == address, storeConnected else { return }
                cartMutation += 1
                cartAssociations = stored
                if let updated { current = updated }
                cart = current
            }
            updateCartReminder(recipe, items: [])
            try await refreshCart()
        } catch {
            if key == cartAssociationsKey(address), addressID == address {
                if (error as? ServiceError)?.status == 401 { clearStoreState() }
                else { try? await refreshCart() }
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
            var stored: [StoreID: CartAssociation] = read(key) ?? [:]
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

    private func cartAssociationsKey(_ address: StoreID) -> String { shopKeyPrefix + "cart-recipes-\(owner)-\(address)" }

    private func cartRemindersKey(_ address: StoreID) -> String { shopKeyPrefix + "cart-missing-\(owner)-\(address)" }

    /// Stores a recipe's shopping checklist for the cart; no items and no servings removes it.
    func updateCartReminder(_ recipe: CartRecipe, items: [CartMissingIngredient], servings: Int? = nil) {
        guard let address = addressID else { return }
        let reminder = items.isEmpty && servings == nil ? nil
            : CartRecipeReminder(recipe: recipe, items: items, servings: servings)
        guard cartRecipeReminders[recipe.id] != reminder else { return }
        cartRecipeReminders[recipe.id] = reminder
        write(cartRecipeReminders, cartRemindersKey(address))
    }

    private func loadCartAssociations() {
        cartAssociations = addressID.flatMap { read(cartAssociationsKey($0)) } ?? [:]
        cartRecipeReminders = addressID.flatMap { read(cartRemindersKey($0)) } ?? [:]
    }

    private func clearStoreState() {
        unavailable = [:]
        storeAccountHint = ""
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
        savedWeeklyMenus = read("weekly-menus-\(owner)") ?? []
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
