import JavaScriptCore
import SwiftUI

struct WeekSettings: Codable, Equatable {
    struct Times: Codable, Equatable {
        var breakfast = 15
        var lunch = 35
        var dinner = 45
    }
    struct Price: Codable, Equatable {
        var pack: Double
        var price: Double
    }
    var budget: Int?
    var people = 1
    var times = Times()
    var training: [Int] = []
    var shopping = [0, 3]
    var prep = "none"
    var likes = ""
    var avoid = ""
    var fiber = false
    var prices: [String: Price] = [:]
}

struct RecipeNutrition: Codable {
    let kcal, protein, fat, carbs, fiber: Double
    var matched: Int?
    var missing: Int?

    func line(fiber included: Bool = false) -> String {
        let amounts = "\(Int(kcal.rounded())) ккал · Б \(Int(protein.rounded())) г · Ж \(Int(fat.rounded())) г · У \(Int(carbs.rounded())) г"
        return included ? amounts + " · клетчатка \(Int(fiber.rounded())) г" : amounts
    }
}

struct WeeklyPlan: Decodable {
    struct Meal: Decodable, Identifiable {
        var id: String { slot }
        let slot, label: String
        let time, batch: Int
        let recipe: Recipe
        let from: Int?
    }
    struct Day: Decodable, Identifiable {
        var id: Int { day }
        let day: Int
        let training: Bool
        let meals: [Meal]
        let nutrition: RecipeNutrition
    }
    struct Purchase: Decodable, Identifiable {
        let id, name, unit: String
        let count: Int
        let pack, price, total: Double
    }
    struct PurchaseDay: Decodable, Identifiable {
        var id: Int { day }
        let day: Int
        let items: [Purchase]
        let total: Double
    }
    struct Shopping: Decodable {
        let days: [PurchaseDay]
        let total: Double
    }
    let budget: Double
    let week: [Day]
    let shopping: Shopping
    let complete, underBudget, usesCatalogSnapshot: Bool
    let requestedCalories: Double
}

struct WeekProduct: Decodable, Identifiable {
    let id, name, unit: String
    let pack, price: Double
}

/// Use the same bundled food data and planning rules as the web UI.
enum WeeklyEngine {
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

    static func plan(_ settings: WeekSettings, kitchen: RecipeSettings.Kitchen) throws -> WeeklyPlan {
        let context = try load(["kitchen-preferences","food-nutrition","weekly-menu"])
        let encoded = try [JSONEncoder().encode(settings),JSONEncoder().encode(kitchen)].map {
            try JSONSerialization.jsonObject(with: $0)
        }
        guard let value = context.objectForKeyedSubscript("buildWeeklyMenu")?.call(withArguments: encoded) else {
            throw ServiceError(message: "Не получилось составить меню.")
        }
        if let error = value.objectForKeyedSubscript("error"), !error.isUndefined, let message = error.toString() {
            throw ServiceError(message: message)
        }
        return try JSONDecoder().decode(WeeklyPlan.self, from: convert(value))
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
    @Environment(AppModel.self) private var model
    @State private var settings = WeekSettings()
    @State private var savedSettings = WeekSettings()
    @State private var plan: WeeklyPlan?
    @State private var hasGenerated = false
    @State private var error = ""
    @State private var prices = [WeekProduct]()
    private let names = ["Понедельник","Вторник","Среда","Четверг","Пятница","Суббота","Воскресенье"]
    private let shortNames = ["Пн","Вт","Ср","Чт","Пт","Сб","Вс"]
    private let timeOptions = [0,5,10,15,20,25,30,35,45,60,90,120]
    private var storage: String { "soupasta-week-menu-v1-" + model.settingsOwner }

    private struct Saved: Codable {
        let settings: WeekSettings
        let planned: Bool
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    RecipeHeading(title: "Меню на неделю")
                    if let calories = model.settings.kitchen.calories {
                        Text("Цель из «Моей кухни» — \(calories) ккал в день.")
                            .foregroundStyle(RecipeStyle.muted)
                    } else {
                        Text("Диета и аллергии берутся из «Моей кухни».")
                            .foregroundStyle(RecipeStyle.muted)
                    }
                    survey {
                        generate()
                        if plan != nil { reader.scrollTo("week-result",anchor: .top) }
                    }
                    .padding(15)
                    .modifier(RecipeOutline(radius: 16))
                    if !error.isEmpty { Text(error).foregroundStyle(RecipeStyle.error) }
                    if let plan { weeklyResult(plan).id("week-result") }
                }
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.ink)
                .padding(.bottom, 20)
                .modifier(RecipePageMargins())
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(RecipeStyle.paper)
        .task(id: storage) { restore() }
        .onChange(of: settings) {
            guard settings != savedSettings else { return }
            savedSettings = settings
            hasGenerated = false
            plan = nil
            error = ""
            save()
        }
        .onChange(of: model.settings.kitchen) { if hasGenerated { generate() } }
    }

    private func survey(submit: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Бюджет на месяц, ֏").fontWeight(.semibold)
            TextField("90 000", value: $settings.budget, format: .number.grouping(.never))
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Бюджет на месяц в драмах")
            Stepper("На сколько человек: \(settings.people)", value: $settings.people, in: 1...8)
            Text("Сколько времени на готовку").fontWeight(.semibold)
            timePicker("Завтрак", $settings.times.breakfast)
            timePicker("Обед", $settings.times.lunch)
            timePicker("Ужин", $settings.times.dinner)
            Text("Предпочтения").fontWeight(.semibold)
            TextField("Чаще в меню", text: $settings.likes, prompt: Text("Рыба, гречка, творог"))
                .textFieldStyle(.roundedBorder).accessibilityLabel("Чаще в меню")
            TextField("Исключить", text: $settings.avoid, prompt: Text("Лук, креветки"))
                .textFieldStyle(.roundedBorder).accessibilityLabel("Исключить")
            DisclosureGroup("Заготовки и дополнительные настройки") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Заготовки", selection: $settings.prep) {
                        Text("Готовить каждый раз").tag("none")
                        Text("Ужин на завтрак следующего дня").tag("breakfast")
                        Text("Ужин на обед следующего дня").tag("lunch")
                        Text("Заготовка на два обеда").tag("twoLunches")
                    }.pickerStyle(.menu)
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
            Button("Составить меню", action: submit)
                .buttonStyle(StoreButtonStyle(prominent: true))
        }
    }

    private func timePicker(_ label: String, _ time: Binding<Int>) -> some View {
        Picker(label, selection: time) {
            ForEach(timeOptions, id: \.self) { value in
                Text(value == 0 ? "Пропускаю" : "До \(value) мин").tag(value)
            }
        }.pickerStyle(.menu)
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
                    .accessibilityLabel("Объём, \(item.unit)")
                TextField("Цена, ֏", value: cost, format: .number, prompt: Text(money(item.price)))
                    .accessibilityLabel("Цена, ֏")
            }
            .textFieldStyle(.roundedBorder).keyboardType(.decimalPad)
        }
        .padding(.vertical, 4)
    }

    private func weeklyResult(_ plan: WeeklyPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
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
            if !plan.complete {
                Text("КБЖУ за день учитывает только выбранные приёмы пищи.").foregroundStyle(RecipeStyle.muted)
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
                }
                .padding(14)
                .modifier(RecipeOutline(radius: 16))
            }
            Text("Готовые порции убери в холодильник до +4 °C в течение 2 часов. Разогрей один раз до 74 °C. Проверяй срок годности и время хранения после открытия на этикетке.")
                .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
        }
    }

    private func dayCard(_ day: WeeklyPlan.Day, target: Double) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            LabeledContent(names[day.day],value: day.training ? "Упор на белок" : "")
                .fontWeight(.semibold)
            Text(day.nutrition.line(fiber: true) + " на человека")
                .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
            if target > 0 && abs(day.nutrition.kcal-target) > target*0.15 {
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
                                Text("Разогреть порцию из меню за \(names[from].lowercased())")
                                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
                            } else if meal.batch > 0 {
                                Text("Приготовить с запасом").font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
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
        prices = WeeklyEngine.products()
        let stored = UserDefaults.standard.data(forKey: storage)
            .flatMap { try? JSONDecoder().decode(Saved.self,from: $0) }
        let loaded = stored?.settings ?? WeekSettings()
        settings = loaded
        savedSettings = loaded
        hasGenerated = stored?.planned == true
        if hasGenerated { generate() } else { plan = nil; error = "" }
    }

    private func generate() {
        hasGenerated = true
        do {
            plan = try WeeklyEngine.plan(settings,kitchen: model.settings.kitchen)
            error = ""
        } catch {
            plan = nil
            self.error = error.localizedDescription
        }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Saved(settings:settings,planned:hasGenerated)) else { return }
        UserDefaults.standard.set(data,forKey:storage)
    }
}
