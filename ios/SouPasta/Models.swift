import Foundation

struct Ingredient: Codable, Hashable {
    let name: String
    let amount: Double
    let unit: String
    var key: String?

    func measure(scale: Double = 1) -> String {
        "\((amount * scale).formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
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
    var art: String?
    var source: String?

    var id: String { historyID ?? title }
    var categoryName: String { category.components(separatedBy: " · ").first ?? category }

    enum CodingKeys: String, CodingKey {
        case historyID = "id"
        case title, description, category, time, difficulty, servings, ingredients, prepSteps, steps, art, source
    }

    static let ideas = [
        Recipe(historyID: "toasts", title: "Тосты с помидорами и базиликом",
               description: "Хрустящий хлеб, спелые помидоры и ароматное оливковое масло.",
               category: "ПЕРЕКУС", time: 15, difficulty: "Легко", servings: 2,
               ingredients: [
                Ingredient(name: "Хлеб", amount: 4, unit: "ломтика", key: "bread"),
                Ingredient(name: "Помидоры", amount: 240, unit: "г", key: "tomato"),
                Ingredient(name: "Базилик", amount: 8, unit: "г", key: "basil"),
                Ingredient(name: "Оливковое масло", amount: 15, unit: "мл", key: "oil")
               ],
               steps: ["Нарежь помидоры кубиками и добавь порванный базилик.", "Подсуши хлеб на горячей сковороде.", "Сбрызни тосты маслом и выложи сверху помидоры."]),
        Recipe(historyID: "buckwheat", title: "Гречка с грибами",
               description: "Подрумяненные шампиньоны и лук превращают простую крупу в ужин.",
               category: "УЖИН", time: 30, difficulty: "Легко", servings: 2,
               ingredients: [
                Ingredient(name: "Гречка", amount: 160, unit: "г", key: "buckwheat"),
                Ingredient(name: "Шампиньоны", amount: 250, unit: "г", key: "mushroom"),
                Ingredient(name: "Репчатый лук", amount: 1, unit: "шт.", key: "onion"),
                Ingredient(name: "Растительное масло", amount: 15, unit: "мл", key: "oil")
               ],
               steps: ["Промой гречку и свари в подсоленной воде до мягкости.", "Нарежь грибы и лук. Обжарь их с маслом до золотистого цвета.", "Перемешай грибы с гречкой и подавай горячей."])
    ]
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

    struct Kitchen: Codable {
        var equipment: [String] = []
        var allergies: [String] = []
    }

    struct Vibe: Codable {
        var budget = Budget.balanced
        var effort = Effort.balanced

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

struct StoreAddress: Decodable, Hashable, Identifiable {
    let id: Int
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
        id = try data.identifier(.id)
        title = try data.decodeIfPresent(String.self, forKey: .title)
        street = try data.decodeIfPresent(String.self, forKey: .street)
        city = try data.decodeIfPresent(String.self, forKey: .city)
        isDefault = try? data.decode(Bool.self, forKey: .isDefault)
    }

    enum CodingKeys: String, CodingKey { case id, title, street, city, isDefault }
}

struct ProductOption: Decodable, Identifiable {
    let id: Int
    let name: String
    let price: Double
    let isKilogram: Bool
    let quantity: Int
    let minimum: Int
    let step: Int
    let photo: URL?

    func cost(_ quantity: Int) -> Double {
        price * (isKilogram ? Double(quantity) / 1000 : Double(quantity))
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        id = try data.identifier(.id)
        name = data.firstText([.nameRu, .nameEn, .nameArm, .name]) ?? "Товар \(id)"
        price = data.number(.price) ?? 0
        isKilogram = (try? data.decode(Bool.self, forKey: .isKilogram)) ?? (data.number(.isKilogram) == 1)
        quantity = try data.identifier(.purchaseQuantity)
        minimum = isKilogram ? max(1, (try? data.identifier(.minimumWeight)) ?? 100) : 1
        step = isKilogram ? max(1, (try? data.identifier(.weightStep)) ?? 50) : 1
        photo = data.firstText([.photo]).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
    }

    enum CodingKeys: String, CodingKey {
        case id, nameRu, nameEn, nameArm, name, price, isKilogram, purchaseQuantity, minimumWeight, weightStep, photo
    }
}

struct StoreCart: Decodable {
    let items: [Line]
    let total: Double?

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        items = try data.decodeIfPresent([Line].self, forKey: .items) ?? []
        total = data.number(.totalPrice)
    }

    enum CodingKeys: String, CodingKey { case items, totalPrice }

    struct Line: Decodable, Identifiable {
        let id: Int
        let name: String
        let amount: String
        let cost: Double?

        init(from decoder: Decoder) throws {
            let data = try decoder.container(keyedBy: CodingKeys.self)
            let product = try? data.nestedContainer(keyedBy: CodingKeys.self, forKey: .product)
            if let id = try? data.identifier(.productId) { self.id = id }
            else if let id = try? data.identifier(.productID) { self.id = id }
            else if let id = try? product?.identifier(.id) { self.id = id }
            else { id = try data.identifier(.id) }
            name = data.firstText([.nameRu, .name]) ?? product?.firstText([.nameRu, .nameEn]) ?? "Товар \(id)"
            if (try? data.decode(Bool.self, forKey: .isKilogram)) == true {
                amount = "\((data.number(.weight) ?? data.number(.count) ?? 0).formatted()) г"
            } else {
                amount = "\((data.number(.count) ?? 0).formatted()) шт."
            }
            cost = data.number(.totalPrice) ?? data.number(.lineTotal) ?? data.number(.total) ?? data.number(.price)
        }

        enum CodingKeys: String, CodingKey {
            case id, productId, productID = "product_id", product, nameRu, nameEn, name
            case count, weight, isKilogram, totalPrice, lineTotal, total, price
        }
    }
}

private extension KeyedDecodingContainer {
    func identifier(_ key: Key) throws -> Int {
        if let number = try? decode(Int.self, forKey: key) { return number }
        if let text = try? decode(String.self, forKey: key), let number = Int(text) { return number }
        throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "Expected numeric product or address ID")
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
