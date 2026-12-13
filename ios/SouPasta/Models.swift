import Foundation

struct Ingredient: Codable, Hashable {
    let name: String
    let amount: Double
    let unit: String
    var key: String?

    func measure(scale: Double = 1) -> String {
        let value = amount * scale
        // «по вкусу», «для подачи»: no number to show.
        guard value > 0 else { return unit }
        return "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
    }
}

struct Recipe: Codable, Hashable, Identifiable {
    var historyID: String?
    let title: String
    let description: String
    let category: String
    let time: Int
    let difficulty: String
    let servings: Int
    var ingredients: [Ingredient]
    var prepSteps: [String]?
    let steps: [String]
    var tips: [String]?
    var art: String?
    var artKey: String?
    var needsIllustration: Bool?
    var source: String?
    var vibe: RecipeSettings.Vibe?
    var vegetarian: Bool?
    var dairyFree: Bool?
    var glutenFree: Bool?
    /// Set on a refined recipe: the id of the original it was changed from, and what was asked to change.
    var revisionOf: String?
    var revisionNote: String?
    /// The page an imported recipe came from.
    var sourceUrl: String?

    var id: String { historyID ?? title }
    var categoryName: String { category.components(separatedBy: " · ").first ?? category }
    var categoryLine: String { category.contains(" · ") ? category : "\(category) · \(time) МИНУТ" }
    var isGenerated: Bool { ["gemini", "openrouter", "groq", "rusapix"].contains(source ?? "") }

    var defaultGradient: String {
        switch categoryName {
        case "ЗАВТРАК": "linear-gradient(135deg,#f2d590,#e9b36e)"
        case "ОБЕД": "linear-gradient(135deg,#d6e1bc,#a8c59d)"
        case "ДЕСЕРТ": "linear-gradient(135deg,#f3c4cf,#efb18f)"
        case "ПЕРЕКУС": "linear-gradient(135deg,#d9c69e,#a9c393)"
        default: "linear-gradient(135deg,#f6d697,#f5b98d)"
        }
    }

    static func artworkKey(for title: String) -> String {
        let name = title.lowercased().replacingOccurrences(of: "ё", with: "е").trimmed
        let base = name.components(separatedBy: .whitespaces)
        let divider = base.firstIndex { ["из", "с", "со", "в", "под"].contains($0) } ?? base.count
        let main = base.prefix(divider).joined(separator: " ")
        let matches = [
            (#"(?:^|\s)(?:смузи|smoothie)(?=\s|$|[,.:])"#, "smoothie"),
            (#"(?:^|\s)(?:салат[а-я]*|оливье|винегрет[а-я]*)(?= |$)"#, "salad"),
            (#"(?:^|\s)ленив[а-я]* вареник[а-я]*(?= |$)"#, "vareniki"),
            (#"(?:^|\s)(?:овсянк[а-я]*|каша)(?= |$)"#, "porridge"),
            (#"(?:^|\s)(?:пельмен[а-я]*|pelmeni|պելմենի)(?= |$)"#, "pelmeni"),
            ("^(?:сэндвич|сендвич|бутерброд|тост|гренк)", "sandwich"),
            ("^(?:торт|кекс|чизкейк|пирожн|маффин)", "cake"),
            ("рамен", "ramen"), (#"(?:^|[\s-])(?:суп(?:\s|$|-)|борщ|бульон|щи(?:\s|$)|солянк|окрошк|уха(?:\s|$))"#, "soup"),
            ("^(?:омлет|яичниц)", "omelet"), ("кесадил", "quesadilla"),
            (#"(?:^|\s)(?:олад|панкейк|блин)"#, "pancakes"), ("карри", "curry"),
            ("^(?:греч|гречнев)", "buckwheat"), ("^(?:рис|ризотто|плов)", "rice"),
        ]
        if let key = matches.first(where: { main.range(of: $0.0, options: .regularExpression) != nil })?.1 { return key }
        if main.range(of: #"(?:^|\s)(?:паста|спагетти|макарон[а-я]*|феттуч[а-я]*|пенне|лингвин[а-я]*)(?= |$)"#, options: .regularExpression) != nil,
           main.range(of: "томатн[а-я]* паст|арахисов[а-я]* паст", options: .regularExpression) == nil {
            return name.contains("лосос") || name.contains("семг") ? "salmon-pasta" : "pasta"
        }
        if main.range(of: #"(?:^|\s)(?:лосос[а-я]*|семг[а-я]*|форел[а-я]*|salmon)(?= |$)"#, options: .regularExpression) != nil { return "salmon" }
        if main.range(of: #"(?:^|\s)(?:курица|цыпленок)(?= |$)"#, options: .regularExpression) != nil { return "chicken" }
        return Self.ideas.first { $0.title.lowercased() == title.lowercased() }?.artKey ?? "plate"
    }

    var illustrationKey: String { id.hasPrefix("week-") ? (artKey ?? "plate") : Self.artworkKey(for: title) }
    var canLoadIllustration: Bool { isGenerated && illustrationKey == "plate" }

    enum CodingKeys: String, CodingKey {
        case historyID = "id"
        case title, description, category, time, difficulty, servings, ingredients, prepSteps, steps, tips
        case art, artKey, needsIllustration, source, vibe, vegetarian, dairyFree, glutenFree
    }

    static let ideas: [Recipe] = {
        guard let url = Bundle.main.url(forResource: "RecipeIdeas", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Recipe].self, from: data)) ?? []
    }()
}

struct RecipeRequest: Codable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case dish, pantry
        var id: Self { self }
        var label: String { self == .dish ? "Знаю блюдо" : "Есть продукты" }
    }

    let kind: Kind
    let text: String
    let pantry: [String]
}

struct HistoryEntry: Codable, Identifiable {
    let id: String
    let createdAt: Double
    let request: RecipeRequest
    var recipes: [Recipe]

    var date: Date { Date(timeIntervalSince1970: createdAt / 1000) }
}

struct RecipeSettings: Codable {
    var servings = 2
    var maxTime: Int?
    var diets: [String] = []
    var recipeVibe = Vibe()
    var kitchen = Kitchen()

    enum Diet: String, Codable, CaseIterable, Identifiable {
        case unrestricted, vegetarian, pescatarian, vegan, dairyFree, glutenFree
        var id: Self { self }
        var title: String {
            switch self {
            case .unrestricted: "Без ограничений"
            case .vegetarian: "Без мяса и рыбы"
            case .pescatarian: "Рыба и морепродукты, без мяса"
            case .vegan: "Растительная"
            case .dairyFree: "Без молочного"
            case .glutenFree: "Без глютена"
            }
        }
        var flags: [String] {
            switch self {
            case .unrestricted, .pescatarian: []
            case .vegan: ["vegetarian","dairyFree"]
            default: [rawValue]
            }
        }
    }

    struct Kitchen: Codable, Equatable {
        var equipment: [String] = []
        var allergies: [String] = []
        var diet: Diet?
        var calories: Int?
    }

    var effectiveDiets: [String] { Array(Set(diets + (kitchen.diet?.flags ?? []))).sorted() }

    var hasVibeChanges: Bool {
        servings != 2 || maxTime != nil || !diets.isEmpty || recipeVibe.budget != .balanced || recipeVibe.effort != .balanced
    }

    struct Vibe: Codable, Hashable {
        var budget = Budget.balanced
        var effort = Effort.balanced

        var summary: String? {
            let labels = [budget == .balanced ? nil : budget.label, effort == .balanced ? nil : effort.label].compactMap { $0 }
            return labels.isEmpty ? nil : labels.joined(separator: " · ")
        }

        enum Budget: String, CaseIterable, Codable, Identifiable {
            case economy, balanced, luxury
            var id: Self { self }
            var label: String {
                switch self {
                case .economy: "Попроще"
                case .balanced: "Обычно"
                case .luxury: "На богатом"
                }
            }
        }

        enum Effort: String, CaseIterable, Codable, Identifiable {
            case lazy, balanced, creative
            var id: Self { self }
            var label: String {
                switch self {
                case .lazy: "Очень лень"
                case .balanced: "Есть силы"
                case .creative: "Заморочиться"
                }
            }
        }
    }
}

/// The supermarkets the app can shop in. The raw value is the server's `shop` field.
enum Shop: String, CaseIterable, Codable, Identifiable, Sendable {
    case yerevanCity = "yerevan-city"
    case zovq

    var id: Self { self }

    var name: String {
        switch self {
        case .yerevanCity: "Yerevan City"
        case .zovq: "Zovq"
        }
    }

    /// Zovq signs in with the site's email and password, Yerevan City with an SMS code.
    var usesPassword: Bool { self == .zovq }

    var site: URL {
        switch self {
        case .yerevanCity: URL(string: "https://yerevan-city.am/")!
        case .zovq: URL(string: "https://zovq.am/ru/account/address")!
        }
    }
}

/// Yerevan City numbers its products and addresses; Zovq uses hexadecimal strings.
/// Both are kept as text, and numbers saved by earlier versions still decode.
struct StoreID: Hashable, Codable, Sendable, CustomStringConvertible, CodingKeyRepresentable {
    let value: String

    init(_ value: String) { self.value = value }
    init(_ value: Int) { self.value = String(value) }

    var description: String { value }

    init(from decoder: Decoder) throws {
        let data = try decoder.singleValueContainer()
        if let number = try? data.decode(Int.self) { value = String(number); return }
        let text = try data.decode(String.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw DecodingError.dataCorruptedError(in: data, debugDescription: "Expected a product or address ID")
        }
        value = text
    }

    func encode(to encoder: Encoder) throws {
        var data = encoder.singleValueContainer()
        try data.encode(value)
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { Int(stringValue) }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { stringValue = String(intValue) }
    }

    var codingKey: CodingKey { Key(stringValue: value) }

    init?<T: CodingKey>(codingKey: T) {
        guard !codingKey.stringValue.isEmpty else { return nil }
        value = codingKey.stringValue
    }
}

struct StoreAddress: Decodable, Hashable, Identifiable {
    let id: StoreID
    let title: String?
    let street: String?
    let city: String?
    let isDefault: Bool?

    var label: String {
        let parts = [title, street, city].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? "Адрес \(id)" : parts.joined(separator: " · ")
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        id = try data.storeID(.id)
        title = try data.decodeIfPresent(String.self, forKey: .title)
        street = try data.decodeIfPresent(String.self, forKey: .street)
        city = try data.decodeIfPresent(String.self, forKey: .city)
        isDefault = try? data.decode(Bool.self, forKey: .isDefault)
    }

    enum CodingKeys: String, CodingKey { case id, title, street, city, isDefault }
}

struct ProductOption: Decodable, Identifiable, Sendable {
    let id: StoreID
    let name: String
    let price: Double
    let isKilogram: Bool
    let quantity: Int
    let minimum: Int
    let step: Int
    let knownQuantity: Bool
    let purchaseCost: Double?
    let substitute: Bool
    let available: Int?
    let photo: URL?

    func orderQuantity(_ proposed: Int) -> Int {
        let extra = min(max(proposed, minimum), max(quantity, 10_000, minimum)) - minimum
        let steps = extra / step + (extra % step == 0 ? 0 : 1)
        let allowed = available.map { max(0, ($0 - minimum) / step) } ?? steps
        return minimum + min(steps, allowed) * step
    }

    func cost(_ quantity: Int) -> Double {
        price * (isKilogram ? Double(quantity) / 1000 : Double(quantity))
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        id = try data.storeID(.id)
        // Zovq names a product in Armenian when its Russian translation is incomplete.
        name = data.firstText([.displayName, .nameRu, .nameEn, .nameArm, .name]) ?? "Товар \(id)"
        price = data.number(.price) ?? 0
        isKilogram = (try? data.decode(Bool.self, forKey: .isKilogram)) ?? (data.number(.isKilogram) == 1)
        quantity = try data.identifier(.purchaseQuantity)
        minimum = isKilogram ? max(1, (try? data.identifier(.minimumWeight)) ?? 100) : 1
        step = isKilogram ? max(1, (try? data.identifier(.weightStep)) ?? 50) : 1
        knownQuantity = (try? data.decode(Bool.self, forKey: .knownQuantity)) ?? false
        purchaseCost = data.number(.purchaseCost)
        substitute = (try? data.decode(Bool.self, forKey: .substitute)) ?? false
        let stock = try? data.nestedContainer(keyedBy: CodingKeys.self, forKey: .stockDetails)
        available = try? stock?.identifier(isKilogram ? .availableWeight : .availableCount)
        photo = data.firstText([.photo]).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
    }

    enum CodingKeys: String, CodingKey {
        case purchaseCost, substitute
        case id, displayName, nameRu, nameEn, nameArm, name, price, isKilogram, purchaseQuantity, minimumWeight, weightStep, knownQuantity, photo
        case stockDetails, availableWeight, availableCount
    }
}

struct StoreCart: Decodable {
    let items: [Line]
    let total: Double?
    let deliveryFee: Double?

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        items = try data.decodeIfPresent([Line].self, forKey: .items) ?? []
        total = data.number(.totalPrice)
        deliveryFee = data.number(.deliveryFee)
    }

    enum CodingKeys: String, CodingKey { case items, totalPrice, deliveryFee }

    struct Line: Decodable, Identifiable {
        let id: StoreID
        let name: String
        let quantity: Int
        let isKilogram: Bool
        let available: Int?
        let minimumWeight: Int?
        let weightStep: Int?
        var amount: String { quantity.formatted() + (isKilogram ? " г" : " шт.") }
        let cost: Double?
        let photo: URL?

        init(from decoder: Decoder) throws {
            let data = try decoder.container(keyedBy: CodingKeys.self)
            let product = try? data.nestedContainer(keyedBy: CodingKeys.self, forKey: .product)
            if let id = try? data.storeID(.productId) { self.id = id }
            else if let id = try? data.storeID(.productID) { self.id = id }
            else if let id = try? product?.storeID(.id) { self.id = id }
            else { id = try data.storeID(.id) }
            name = data.firstText([.nameRu, .name]) ?? product?.firstText([.nameRu, .nameEn]) ?? "Товар \(id)"
            isKilogram = (try? data.decode(Bool.self, forKey: .isKilogram)) ?? (data.number(.isKilogram) == 1)
            let count = (try? data.identifier(.count)) ?? 0
            quantity = isKilogram ? (try? data.identifier(.weight)) ?? count : count
            let stock = (try? data.identifier(isKilogram ? .availableWeight : .availableCount)) ?? 0
            available = stock > 0 ? stock : nil
            minimumWeight = (try? data.identifier(.minimumWeight)) ?? (try? product?.identifier(.minimumWeight))
            weightStep = (try? data.identifier(.weightStep)) ?? (try? product?.identifier(.weightStep))
            cost = data.number(.totalPrice) ?? data.number(.lineTotal) ?? data.number(.total) ?? data.number(.price)
            let photoKeys: [CodingKeys] = [.photo, .imageUrl, .image]
            photo = (photoKeys.compactMap { try? data.decode(String.self, forKey: $0) }
                     + photoKeys.compactMap { try? product?.decode(String.self, forKey: $0) })
                .compactMap(URL.init(string:)).first { $0.scheme == "https" }
        }

        enum CodingKeys: String, CodingKey {
            case id, productId, productID = "product_id", product, nameRu, nameEn, name
            case count, weight, isKilogram, totalPrice, lineTotal, total, price, photo, imageUrl, image
            case availableWeight, availableCount, minimumWeight, weightStep
        }
    }
}

private extension KeyedDecodingContainer {
    func identifier(_ key: Key) throws -> Int {
        if let number = try? decode(Int.self, forKey: key) { return number }
        if let text = try? decode(String.self, forKey: key), let number = Int(text) { return number }
        throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "Expected numeric product or address ID")
    }

    func storeID(_ key: Key) throws -> StoreID {
        if let number = try? decode(Int.self, forKey: key) { return StoreID(number) }
        if let text = (try? decode(String.self, forKey: key))?.trimmed, !text.isEmpty { return StoreID(text) }
        throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "Expected a product or address ID")
    }

    func number(_ key: Key) -> Double? {
        if let number = try? decode(Double.self, forKey: key), number.isFinite { return number }
        if let text = try? decode(String.self, forKey: key), let number = Double(text), number.isFinite { return number }
        return nil
    }

    func firstText(_ keys: [Key]) -> String? {
        for key in keys {
            if let value = try? decode(String.self, forKey: key), !value.isEmpty { return value }
        }
        return nil
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    var ingredientList: [String] {
        var seen = Set<String>()
        return split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline })
            .map { String($0).trimmed }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
}
