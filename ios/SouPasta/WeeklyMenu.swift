import JavaScriptCore
import SwiftUI

struct WeekSettings: Codable, Equatable, Sendable {
    struct Times: Codable, Equatable, Sendable {
        var breakfast = 15
        var lunch = 35
        var dinner = 45
    }
    struct Price: Codable, Equatable, Sendable {
        var pack: Double
        var price: Double
    }
    struct Goals: Codable, Equatable, Sendable {
        var kcal: Int?
        var protein: Int?
        var fat: Int?
        var carbs: Int?
    }
    var goals: Goals?
    var budget: Int?
    var weeklyBudget: Int?
    var people = 1
    var times = Times()
    var training: [Int] = []
    var shopping = [0, 3]
    var prep = "none"
    var prepSlots: [String]?
    var likes = ""
    var avoid = ""
    var fiber = false
    var prices: [String: Price] = [:]
}

struct RecipeNutrition: Codable {
    let kcal, protein, fat, carbs, fiber: Double
    var matched: Int?
    var missing: Int?
    var missingIngredients: [String]?

    func line(fiber included: Bool = false) -> String {
        let amounts = "\(Int(kcal.rounded())) ккал · Б \(Int(protein.rounded())) г · Ж \(Int(fat.rounded())) г · У \(Int(carbs.rounded())) г"
        return included ? amounts + " · клетчатка \(Int(fiber.rounded())) г" : amounts
    }
}

struct WeeklyPlan: Codable {
    struct Meal: Codable, Identifiable {
        struct Destination: Codable {
            let day: Int
            let slot: String
        }
        var id: String { slot }
        let slot, label: String
        let time, batch: Int
        let recipe: Recipe
        let from: Int?
        let fromSlot: String?
        let destinations: [Destination]?
    }
    struct Day: Codable, Identifiable {
        var id: Int { day }
        let day: Int
        let training: Bool
        let meals: [Meal]
        let nutrition: RecipeNutrition
        let goalGaps: [String]?
    }
    struct Purchase: Codable, Identifiable {
        let id, name, unit: String
        let count: Int
        let pack, price, total, requiredAmount: Double
    }
    struct PurchaseDay: Codable, Identifiable {
        var id: Int { day }
        let day: Int
        let items: [Purchase]
        let total: Double
    }
    struct Shopping: Codable {
        let days: [PurchaseDay]
        let total: Double
    }
    let budget: Double
    let week: [Day]
    let shopping: Shopping
    let complete, underBudget, usesCatalogSnapshot: Bool
    let hasBatches, batchRequested: Bool
    let requestedCalories: Double
    let dayGoals: [String: Int]?
    let closerBudget: Double?
}

struct SavedWeeklyMenu: Codable, Identifiable {
    let id: UUID
    let createdAt: Date
    let plan: WeeklyPlan
}

struct WeekProduct: Decodable, Identifiable {
    let id, name, unit: String
    let pack, price: Double
}

/// Use the same bundled food data and planning rules as the web UI.
enum WeeklyEngine {
    struct RecipeRequest: Decodable, Sendable {
        let dish: String
        let maxTime: Int
    }

    private static func load(_ names: [String]) throws -> JSContext {
        guard let context = JSContext() else { throw ServiceError(message: "Не удалось открыть расчёт меню.") }
        for name in names {
            guard let url = Bundle.main.url(forResource: name, withExtension: "mjs") else {
                throw ServiceError(message: "Не удалось загрузить данные для меню.")
            }
            let source = try String(contentsOf: url, encoding: .utf8)
                .replacingOccurrences(of: #"(?m)^(?:import |export \{).*;\s*$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"(?m)^export (?=(?:function|const) )"#, with: "", options: .regularExpression)
            context.evaluateScript(source, withSourceURL: url)
            if context.exception != nil { throw ServiceError(message: "Не удалось загрузить данные для расчёта.") }
        }
        return context
    }

    private static func convert(_ value: JSValue) throws -> Data {
        guard let object = value.toObject(), JSONSerialization.isValidJSONObject(object) else {
            throw ServiceError(message: "Не получилось рассчитать меню.")
        }
        return try JSONSerialization.data(withJSONObject: object)
    }

    private static func call(_ name: String, _ arguments: [any Encodable]) throws -> JSValue {
        let context = try load(["kitchen-preferences", "food-nutrition", "weekly-menu"])
        let encoder = JSONEncoder()
        let encoded = try arguments.map { try JSONSerialization.jsonObject(with: encoder.encode($0)) }
        guard let value = context.objectForKeyedSubscript(name)?.call(withArguments: encoded), context.exception == nil else {
            throw ServiceError(message: "Не получилось составить меню.")
        }
        return value
    }

    static func plan(_ settings: WeekSettings, kitchen: RecipeSettings.Kitchen,
                     candidates: [Recipe], ratings: [String: RecipeRating]) throws -> WeeklyPlan {
        let value = try call("buildWeeklyMenu", [settings, kitchen, candidates, ratings])
        if let error = value.objectForKeyedSubscript("error"), !error.isUndefined, let message = error.toString() {
            throw ServiceError(message: message)
        }
        return try JSONDecoder().decode(WeeklyPlan.self, from: convert(value))
    }

    static func requests(_ settings: WeekSettings, kitchen: RecipeSettings.Kitchen, ratings: [String: RecipeRating]) -> [RecipeRequest] {
        guard let value = try? call("weeklyRecipeRequests", [settings, ratings, kitchen]),
              let data = try? convert(value) else { return [] }
        return (try? JSONDecoder().decode([RecipeRequest].self, from: data)) ?? []
    }

    static func tasting(_ settings: WeekSettings, kitchen: RecipeSettings.Kitchen, ratings: [String: RecipeRating]) -> [Recipe] {
        guard let value = try? call("weeklyTastingRecipes", [settings, kitchen, Recipe.ideas, ratings]),
              let data = try? convert(value) else { return [] }
        return (try? JSONDecoder().decode([Recipe].self, from: data)) ?? []
    }

    static func products() -> [WeekProduct] {
        guard let context = try? load(["kitchen-preferences","food-nutrition","weekly-menu"]),
              let list = context.objectForKeyedSubscript("weeklyProducts")?.call(withArguments: []),
              let data = try? convert(list) else { return [] }
        return (try? JSONDecoder().decode([WeekProduct].self, from: data)) ?? []
    }

    static func nutrition(_ recipe: Recipe) -> RecipeNutrition? {
        guard let context = try? load(["food-nutrition"]),
              let encoded = try? JSONEncoder().encode(recipe),
              let object = try? JSONSerialization.jsonObject(with: encoded),
              let value = context.objectForKeyedSubscript("recipeNutrition")?.call(withArguments: [object]),
              let data = try? convert(value) else { return nil }
        return try? JSONDecoder().decode(RecipeNutrition.self, from: data)
    }

    struct PriceEstimate: Decodable {
        let amount: Double?
        let missing: Int
    }

    static func priceEstimate(_ items: [Ingredient], options: [[ProductOption]]) -> PriceEstimate? {
        guard let context = try? load(["food-nutrition"]),
              let encoded = try? JSONEncoder().encode(items),
              let ingredients = try? JSONSerialization.jsonObject(with: encoded) else { return nil }
        let prices = options.map { products in
            products.filter { !$0.substitute }.compactMap { product -> [String: Double]? in
                guard let purchase = product.purchaseCost else { return nil }
                return ["purchaseCost": purchase]
            }
        }
        guard let value = context.objectForKeyedSubscript("recipePriceEstimate")?.call(withArguments: [ingredients, prices]),
              let data = try? convert(value) else { return nil }
        return try? JSONDecoder().decode(PriceEstimate.self, from: data)
    }

    static func referenceCost(_ item: Ingredient, scale: Double) -> Double? {
        guard let context = try? load(["food-nutrition"]),
              let encoded = try? JSONEncoder().encode(item),
              let ingredient = try? JSONSerialization.jsonObject(with: encoded),
              let value = context.objectForKeyedSubscript("referenceIngredientCost")?.call(withArguments: [ingredient, scale]),
              value.isNumber else { return nil }
        return value.toDouble()
    }

    static func fits(_ recipe: Recipe, diet: RecipeSettings.Diet) -> Bool {
        if diet == .unrestricted { return true }
        guard let context = try? load(["food-nutrition"]),
              let data = try? JSONEncoder().encode(recipe),
              let object = try? JSONSerialization.jsonObject(with: data),
              let result = context.objectForKeyedSubscript("matchesKitchenDiet")?.call(withArguments: [object,diet.rawValue])
        else { return false }
        return result.toBool()
    }
}

struct WeeklyMenuView: View {
    let openRecipe: (Recipe) -> Void
    let signIn: () -> Void
    let openCart: () -> Void
    let dockClearance: CGFloat
    var savedMenu: SavedWeeklyMenu? = nil
    var showSaved: (() -> Void)? = nil
    @Environment(AppModel.self) private var model
    @State private var settings = WeekSettings()
    @State private var savedSettings = WeekSettings()
    @State private var plan: WeeklyPlan?
    @State private var hasGenerated = false
    @State private var generating = false
    @State private var generation: Task<Void, Never>?
    @State private var newCandidates: [Recipe] = []
    @State private var tasting: TasteSession?
    @State private var aiUnavailable = false
    @State private var error = ""
    @State private var prices = [WeekProduct]()
    @State private var shoppingDay: Int?
    @State private var savedID: UUID?
    @FocusState private var focusedField: Field?
    private enum Field: Hashable { case budget, likes, avoid, goal(String), pack(String), price(String) }
    private let names = ["Понедельник","Вторник","Среда","Четверг","Пятница","Суббота","Воскресенье"]
    private let shortNames = ["Пн","Вт","Ср","Чт","Пт","Сб","Вс"]
    private let timeOptions = [0,5,10,15,20,25,30,35,45,60,90,120]
    private let mealOptions = [("breakfast","Завтрак"),("lunch","Обед"),("dinner","Ужин")]
    private let goalNames = [("kcal","Калории"),("protein","Белки"),("fat","Жиры"),("carbs","Углеводы")]
    private var storage: String { "soupasta-week-menu-v1-" + model.settingsOwner }

    private struct Saved: Codable {
        let settings: WeekSettings
        let planned: Bool
        let result: WeeklyPlan?
        let candidates: [Recipe]?
        let aiUnavailable: Bool?
    }

    private struct TasteSession: Identifiable {
        let id = UUID()
        let recipes: [Recipe]
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    RecipeHeading(title: "Меню на неделю")
                    if let savedMenu {
                        Text("Сохранено " + savedMenu.createdAt.formatted(date: .long, time: .omitted))
                            .foregroundStyle(RecipeStyle.muted)
                        weeklyResult(savedMenu.plan)
                    } else {
                        if let calories = model.settings.kitchen.calories {
                            Text("Цель из «Моей кухни» — \(calories) ккал в день.")
                                .foregroundStyle(RecipeStyle.muted)
                        } else {
                            Text("Диета и аллергии берутся из «Моей кухни».")
                                .foregroundStyle(RecipeStyle.muted)
                        }
                        survey {
                            focusedField = nil
                            submit()
                        }
                        .disabled(generating)
                        .padding(15)
                        .modifier(RecipeOutline(radius: 16))
                        if generating {
                            ProgressView("Подбираю блюда на неделю…").foregroundStyle(RecipeStyle.muted)
                        }
                        if !error.isEmpty { Text(error).foregroundStyle(RecipeStyle.error) }
                        if let plan { weeklyResult(plan).id("week-result") }
                    }
                }
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.ink)
                .padding(.bottom, max(20, dockClearance + 12))
                .modifier(RecipePageMargins())
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: plan != nil) { _, ready in
                if ready { reader.scrollTo("week-result", anchor: .top) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focusedField != nil {
                Button("Готово") { focusedField = nil }
                    .buttonStyle(.glass)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .background { RecipeStyle.paper.ignoresSafeArea() }
        .sheet(item: $tasting) { session in
            WeeklyTasteDeck(recipes: session.recipes) {
                tasting = nil
                generate(online: true)
            }
        }
        .task(id: storage) { if savedMenu == nil { restore() } }
        .onChange(of: settings) {
            guard settings != savedSettings else { return }
            savedSettings = settings
            hasGenerated = false
            savedID = nil
            shoppingDay = nil
            plan = nil
            error = ""
            aiUnavailable = false
            newCandidates = []
            save()
        }
        .onChange(of: model.settings.kitchen) {
            if savedMenu == nil && (hasGenerated || generating) { generate() }
        }
    }

    private func survey(submit: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Бюджет на неделю, ֏").fontWeight(.semibold)
                TextField("20 000", value: $settings.weeklyBudget, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: .budget)
                    .modifier(WeekInput())
                    .accessibilityLabel("Бюджет на неделю в драмах")
                Stepper("Человек · \(settings.people)", value: $settings.people, in: 1...8)
            }
            WeekRule()
            VStack(alignment: .leading, spacing: 4) {
                Text("Время на готовку, не дольше").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                timePicker("Завтрак", $settings.times.breakfast)
                timePicker("Обед", $settings.times.lunch)
                timePicker("Ужин", $settings.times.dinner)
            }
            WeekRule()
            VStack(alignment: .leading, spacing: 8) {
                Text("Предпочтения и ограничения").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Text("Чаще в меню").foregroundStyle(RecipeStyle.muted)
                TextField("Чаще в меню", text: $settings.likes, prompt: Text("Рыба, гречка, творог"))
                    .focused($focusedField, equals: .likes)
                    .modifier(WeekInput())
                    .accessibilityLabel("Чаще в меню")
                Text("Исключить").foregroundStyle(RecipeStyle.muted)
                TextField("Исключить", text: $settings.avoid, prompt: Text("Лук, креветки"))
                    .focused($focusedField, equals: .avoid)
                    .modifier(WeekInput())
                    .accessibilityLabel("Исключить")
            }
            WeekRule()
            DisclosureGroup("Цель по КБЖУ на человека") {
                VStack(spacing: 8) {
                    goalField("Ккал", \.kcal, max: 10000)
                    goalField("Белки, г", \.protein, max: 500)
                    goalField("Жиры, г", \.fat, max: 500)
                    goalField("Углеводы, г", \.carbs, max: 1000)
                }
                .padding(.top, 6)
            }
            WeekRule()
            prepSettings
            DisclosureGroup("Дополнительные настройки") {
                VStack(alignment: .leading, spacing: 10) {
                    dayPicker("Дни закупок", selected: $settings.shopping)
                    dayPicker("Дни с упором на белок · по желанию", selected: $settings.training)
                    Toggle("Больше клетчатки", isOn: $settings.fiber)
                    DisclosureGroup("Свои цены") {
                        Text("Базовые цены из каталога Yerevan City от 9 декабря. Здесь можно указать свои объёмы и цены.")
                            .foregroundStyle(RecipeStyle.muted).padding(.vertical, 4)
                        ForEach(prices) { item in priceRow(item) }
                    }
                }
                .padding(.top, 6)
            }
            Button(generating ? "Подбираю меню…" : "Составить меню", action: submit)
                .buttonStyle(StoreButtonStyle(prominent: true))
        }
    }

    private var prepSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Готовка заранее").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
            Toggle("Готовить сразу на несколько дней", isOn: Binding {
                settings.prep == "multi"
            } set: { enabled in
                settings.prep = enabled ? "multi" : "none"
            })
            if settings.prep != "multi" {
                Picker("Когда готовить", selection: $settings.prep) {
                    Text("Готовить каждый раз").tag("none")
                    Text("Ужин на завтрак следующего дня").tag("breakfast")
                    Text("Ужин на обед следующего дня").tag("lunch")
                    Text("Заготовка на два следующих обеда").tag("twoLunches")
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(RecipeStyle.accentInk)
            }
            if settings.prep == "multi" {
                Text("На какие приёмы оставлять порции на ближайшие два дня")
                    .foregroundStyle(RecipeStyle.muted)
                ForEach(mealOptions, id: \.0) { slot, label in
                    Toggle(label, isOn: Binding {
                        (settings.prepSlots ?? mealOptions.map(\.0)).contains(slot)
                    } set: { active in
                        let current = Set(settings.prepSlots ?? mealOptions.map(\.0))
                        let next = active ? current.union([slot]) : current.subtracting([slot])
                        settings.prepSlots = mealOptions.map(\.0).filter { next.contains($0) }
                    })
                }
            }
        }
    }

    private func goalField(_ label: String, _ key: WritableKeyPath<WeekSettings.Goals, Int?>, max limit: Int) -> some View {
        let value = Binding<Int?> {
            settings.goals?[keyPath: key]
        } set: { newValue in
            var goals = settings.goals ?? .init()
            goals[keyPath: key] = newValue.map { max(1, min($0, limit)) }
            settings.goals = goals
        }
        return LabeledContent(label) {
            TextField("—", value: value, format: .number.grouping(.never))
                .keyboardType(.numberPad)
                .focused($focusedField, equals: .goal(label))
                .modifier(WeekInput())
                .frame(maxWidth: 110)
                .accessibilityLabel(label)
        }
    }

    private func timePicker(_ label: String, _ time: Binding<Int>) -> some View {
        HStack {
            Text(label)
            Spacer()
            Picker(label, selection: time) {
                ForEach(timeOptions, id: \.self) { value in
                    Text(value == 0 ? "Пропускаю" : "\(value) мин").tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(RecipeStyle.accentInk)
            .accessibilityLabel(label + " · время на готовку")
        }
        .frame(minHeight: 44)
    }

    private func dayPicker(_ label: String, selected: Binding<[Int]>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).fontWeight(.semibold)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40),spacing: 4)],spacing: 4) {
                ForEach(names.indices,id: \.self) { day in
                    let active = selected.wrappedValue.contains(day)
                    Button(shortNames[day]) {
                        if active { selected.wrappedValue.removeAll { $0 == day } }
                        else { selected.wrappedValue.append(day); selected.wrappedValue.sort() }
                    }
                    .buttonStyle(StoreButtonStyle(selected: active))
                    .accessibilityLabel(names[day])
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }

    private func priceRow(_ item: WeekProduct) -> some View {
        let amount = Binding<Double?>(
            get: { settings.prices[item.id]?.pack },
            set: { value in
                if value == nil && settings.prices[item.id]?.price == item.price { settings.prices.removeValue(forKey: item.id) }
                else { settings.prices[item.id] = .init(pack:value ?? item.pack,price:settings.prices[item.id]?.price ?? item.price) }
            })
        let cost = Binding<Double?>(
            get: { settings.prices[item.id]?.price },
            set: { value in
                if value == nil && settings.prices[item.id]?.pack == item.pack { settings.prices.removeValue(forKey: item.id) }
                else { settings.prices[item.id] = .init(pack:settings.prices[item.id]?.pack ?? item.pack,price:value ?? item.price) }
            })
        return VStack(alignment: .leading, spacing: 5) {
            Text(item.name).fontWeight(.medium)
            HStack {
                TextField("Объём, \(item.unit)", value: amount, format: .number, prompt: Text("\(item.pack.formatted()) \(item.unit)"))
                    .focused($focusedField, equals: .pack(item.id))
                    .modifier(WeekInput())
                    .accessibilityLabel("Объём, \(item.unit)")
                TextField("Цена, ֏", value: cost, format: .number, prompt: Text(money(item.price)))
                    .focused($focusedField, equals: .price(item.id))
                    .modifier(WeekInput())
                    .accessibilityLabel("Цена, ֏")
            }
            .keyboardType(.decimalPad)
        }
        .padding(.vertical, 4)
    }

    private func weeklyResult(_ plan: WeeklyPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if savedMenu == nil {
                if let savedID, model.savedWeeklyMenus.contains(where: { $0.id == savedID }) {
                    Label("Меню сохранено", systemImage: "checkmark.circle")
                        .foregroundStyle(RecipeStyle.accentInk)
                    if let showSaved {
                        Button("Открыть сохранённое", action: showSaved).buttonStyle(StoreButtonStyle())
                    }
                } else {
                    Button("Сохранить меню", systemImage: "bookmark") {
                        savedID = model.saveWeeklyMenu(plan)
                    }
                    .buttonStyle(StoreButtonStyle())
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Бюджет на 7 дней", value: money(plan.budget))
                LabeledContent("Продукты", value: money(plan.shopping.total)).fontWeight(.bold)
                Text(plan.underBudget ? "Остаётся "+money(plan.budget-plan.shopping.total) : "Дороже бюджета на "+money(plan.shopping.total-plan.budget))
                Text(plan.usesCatalogSnapshot ? "Расчёт по упаковкам. Часть цен из каталога от 9 декабря. Без доставки." : "Расчёт по ценам из анкеты. Без доставки.")
                    .font(RecipeStyle.font(12))
            }
            .padding(14)
            .modifier(RecipeOutline(surface: RecipeStyle.accentSoft,border: RecipeStyle.accentLine,radius: 16))
            Text("Рацион на неделю").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if let goals = plan.dayGoals, !goals.isEmpty {
                Text("Цель на день · " + goalNames.compactMap { key, name in
                    let unit = key == "kcal" ? "ккал" : "г"
                    return goals[key].map { "\(name) \($0) \(unit)" }
                }.joined(separator: " · "))
                .foregroundStyle(RecipeStyle.muted)
                if plan.week.contains(where: { $0.goalGaps?.isEmpty == false }) {
                    Text("Часть дней выходит за цель по КБЖУ более чем на 15%.")
                        .foregroundStyle(RecipeStyle.accentInk)
                }
                if let closerBudget = plan.closerBudget {
                    Text("Из рассчитанных вариантов меню ближе к цели стоит от \(money(closerBudget)) за неделю.")
                        .foregroundStyle(RecipeStyle.muted)
                }
            }
            if savedMenu == nil && aiUnavailable {
                Text("Новые рецепты сейчас недоступны. Подбор использует доступные блюда и твои оценки.")
                    .foregroundStyle(RecipeStyle.muted)
            }
            if !plan.complete {
                Text("КБЖУ за день учитывает только выбранные приёмы пищи.").foregroundStyle(RecipeStyle.muted)
            }
            Text("КБЖУ рассчитано приблизительно.").foregroundStyle(RecipeStyle.muted)
            if plan.batchRequested && !plan.hasBatches {
                Text("С выбранным временем и бюджетом не нашлось блюда для заготовки.")
                    .foregroundStyle(RecipeStyle.muted)
            }
            ForEach(plan.week) { day in dayCard(day, target: plan.complete ? plan.requestedCalories : 0) }
            Text("Список покупок").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            ForEach(plan.shopping.days) { day in
                VStack(alignment: .leading, spacing: 9) {
                    LabeledContent(names[day.day],value: money(day.total)).fontWeight(.semibold)
                    ForEach(day.items) { item in
                        Divider()
                        LabeledContent {
                            Text(money(item.total)).fontWeight(.semibold)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text("\(item.count) × \(item.pack.formatted()) \(item.unit) · \(money(item.price)) за единицу")
                                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
                            }
                        }
                    }
                    Button(shoppingDay == day.day ? "Свернуть подбор" : "Выбрать товары в City") {
                        shoppingDay = shoppingDay == day.day ? nil : day.day
                    }
                    .buttonStyle(StoreButtonStyle())
                    if shoppingDay == day.day {
                        RecipeCartPanel(shoppingDay: day, title: "Меню · " + names[day.day], signIn: signIn, openCart: openCart)
                            .id(day.day)
                    }
                }
                .padding(14)
                .modifier(RecipeOutline(radius: 16))
            }
            if plan.hasBatches {
                Text("Разложи готовое блюдо по контейнерам и убери в холодильник при температуре до +4 °C в течение 2 часов. Разогревай только нужную порцию до 74 °C.")
                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
            }
        }
    }

    private func mealName(_ slot: String?) -> String? {
        mealOptions.first { $0.0 == slot }?.1.lowercased()
    }

    private func dayCard(_ day: WeeklyPlan.Day, target: Double) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            LabeledContent(names[day.day],value: day.training ? "Упор на белок" : "")
                .fontWeight(.semibold)
            Text(day.nutrition.line(fiber: true) + " на человека")
                .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
            if let gaps = day.goalGaps, !gaps.isEmpty {
                let names = goalNames.filter { gaps.contains($0.0) }.map { $0.1.lowercased() }
                Text("Вне цели · " + names.joined(separator: ", "))
                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.accentInk)
            } else if day.goalGaps == nil && target > 0 && abs(day.nutrition.kcal-target) > target*0.15 {
                Text("Калорийность отличается от цели.").font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
            }
            ForEach(day.meals) { meal in
                Divider()
                Button { openRecipe(meal.recipe) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(meal.label) · \(meal.time) мин").font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
                            Text(meal.recipe.title).fontWeight(.semibold)
                            if let from = meal.from {
                                let period = mealName(meal.fromSlot)
                                let source = [shortNames[from], period].compactMap { $0 }.joined(separator: ", ")
                                Text("Разогреть порцию · заготовка из меню на " + source)
                                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
                            } else if let destinations = meal.destinations, !destinations.isEmpty {
                                let portions = destinations.map { destination in
                                    shortNames[destination.day] + ", " + (mealName(destination.slot) ?? destination.slot)
                                }.joined(separator: " · ")
                                Text("Приготовить \(meal.recipe.servings) порц. · оставить на " + portions)
                                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(RecipeStyle.accent)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .modifier(RecipeOutline(radius: 16))
    }

    private func restore() {
        generation?.cancel()
        generating = false
        tasting = nil
        prices = WeeklyEngine.products()
        let stored = UserDefaults.standard.data(forKey: storage)
            .flatMap { try? JSONDecoder().decode(Saved.self,from: $0) }
        var loaded = stored?.settings ?? WeekSettings()
        if loaded.weeklyBudget == nil, let monthly = loaded.budget {
            loaded.weeklyBudget = Int((Double(max(0,min(monthly,10_000_000))) * 7 / (365.2425 / 12)).rounded(.down))
        }
        loaded.budget = nil
        settings = loaded
        savedSettings = loaded
        hasGenerated = stored?.planned == true
        newCandidates = stored?.candidates ?? []
        aiUnavailable = stored?.aiUnavailable == true
        plan = stored?.result
        error = ""
        if hasGenerated && plan == nil { generate() }
    }

    private func submit() {
        if model.ratings.count < 5 && !model.ratings.values.contains(where: \.liked),
           (settings.weeklyBudget ?? 0) > 0 {
            let recipes = WeeklyEngine.tasting(settings, kitchen: model.settings.kitchen, ratings: model.ratings)
            if !recipes.isEmpty {
                tasting = TasteSession(recipes: recipes)
                return
            }
        }
        generate(online: true)
    }

    private func generate(online: Bool = false) {
        generation?.cancel()
        savedID = nil
        error = ""
        generating = true
        let owner = model.settingsOwner
        let requested = settings
        let kitchen = model.settings.kitchen
        let ratings = model.ratings
        let personal = Array((model.favorites + model.history.prefix(16).flatMap(\.recipes)).prefix(40))
        let canFetch = online && (requested.weeklyBudget ?? 0) > 0
            && [requested.times.breakfast, requested.times.lunch, requested.times.dinner].contains(where: { $0 >= 5 })
        generation = Task {
            let fresh = canFetch ? await model.weeklyRecipeCandidates(requested) : []
            guard !Task.isCancelled, owner == model.settingsOwner, requested == settings else { return }
            newCandidates = Array((fresh + newCandidates).prefix(12))
            if canFetch { aiUnavailable = fresh.isEmpty }
            let candidates = newCandidates + personal + Recipe.ideas
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try WeeklyEngine.plan(requested, kitchen: kitchen, candidates: candidates, ratings: ratings)
                }.value
                guard !Task.isCancelled, owner == model.settingsOwner, requested == settings else { return }
                plan = result
                hasGenerated = true
                if online { model.generationDidComplete() }
            } catch {
                guard !Task.isCancelled, owner == model.settingsOwner, requested == settings else { return }
                plan = nil
                hasGenerated = false
                self.error = error.localizedDescription
            }
            generating = false
            save()
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Saved(settings: settings, planned: hasGenerated,
                                                       result: plan, candidates: newCandidates, aiUnavailable: aiUnavailable)) else { return }
        UserDefaults.standard.set(data,forKey:storage)
    }
}

private struct WeeklyTasteDeck: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recipes: [Recipe]
    let finish: () -> Void
    @State private var index = 0
    @GestureState private var offset: CGFloat = 0

    var body: some View {
        ScrollView {
            if recipes.indices.contains(index) {
                let recipe = recipes[index]
                VStack(alignment: .leading, spacing: 16) {
                    Text("Что тебе по вкусу?").font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text("Вправо — нравится, влево — не моё. \(index + 1) из \(recipes.count).")
                        .foregroundStyle(RecipeStyle.muted)
                    VStack(alignment: .leading, spacing: 0) {
                        RecipeCover(recipe: recipe)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(recipe.title).font(.title3.bold())
                            Text(recipe.description).foregroundStyle(RecipeStyle.muted)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .modifier(RecipeOutline(radius: 18))
                    .clipShape(.rect(cornerRadius: 18))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("week-taste-card")
                    .offset(x: offset)
                    .rotationEffect(.degrees(reduceMotion ? 0 : Double(offset / 25)))
                    .gesture(DragGesture(minimumDistance: 18)
                        .updating($offset) { value, state, _ in
                            if abs(value.translation.width) > abs(value.translation.height) { state = value.translation.width }
                        }
                        .onEnded { value in
                            let width = value.translation.width
                            if abs(width) > 65 && abs(width) > abs(value.translation.height) {
                                rate(recipe, liked: width > 0)
                            }
                        })
                    HStack {
                        Button("Не моё", systemImage: "xmark") { rate(recipe, liked: false) }
                            .buttonStyle(StoreButtonStyle())
                        Spacer(minLength: 8)
                        Button("Нравится", systemImage: "heart") { rate(recipe, liked: true) }
                            .buttonStyle(StoreButtonStyle(prominent: true))
                    }
                    Button(index == 0 ? "Пропустить" : "Составить меню") { finish() }
                        .buttonStyle(StoreButtonStyle())
                }
                .padding(24)
            }
        }
        .foregroundStyle(RecipeStyle.ink)
        .background { RecipeStyle.paper.ignoresSafeArea() }
        .sensoryFeedback(.selection, trigger: index)
    }

    private func rate(_ recipe: Recipe, liked: Bool) {
        guard recipes.indices.contains(index), recipes[index].id == recipe.id else { return }
        model.rate(recipe, liked: liked)
        index += 1
        if index == recipes.count { finish() }
    }
}


private struct WeekInput: ViewModifier {
    func body(content: Content) -> some View {
        content.textFieldStyle(.plain)
            .padding(10)
            .frame(minHeight: 44)
            .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 10))
    }
}

private struct WeekRule: View {
    var body: some View { Divider().overlay(RecipeStyle.line).accessibilityHidden(true) }
}
