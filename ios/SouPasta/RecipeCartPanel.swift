import SwiftUI

struct RecipeCostEstimate: Equatable {
    var amount: Double?
    let note: String
}

struct RecipeCartPanel: View {
    private enum Lookup {
        case results(SouPastaAPI.Options)
        case failed(String)

        var products: [ProductOption] {
            if case .results(let result) = self { return result.products }
            return []
        }
    }

    private struct CatalogContext: Equatable {
        let shop: Shop
        let address: StoreID?
        let servings: Int
        let allergies: [String]
    }

    private struct Search: Equatable {
        let context: CatalogContext
        let retry: Int
    }

    private struct ProductKey: Hashable {
        let ingredient: Int
        let product: StoreID
    }

    @Environment(AppModel.self) private var model
    let source: CartRecipe
    let items: [Ingredient]
    let servings: Int
    let scale: Double
    let pantry: [String]
    let weekShopping: Bool
    let signIn: () -> Void
    let openCart: () -> Void
    let reportCost: ((RecipeCostEstimate) -> Void)?
    let focus: CartShoppingFocus?
    let reveal: (String) -> Void

    static let panelID = "shopping-panel"
    static func ingredientID(_ index: Int) -> String { "shopping-ingredient-\(index)" }

    init(recipe: Recipe, servings: Int, pantry: [String], signIn: @escaping () -> Void,
         openCart: @escaping () -> Void, reportCost: @escaping (RecipeCostEstimate) -> Void,
         focus: CartShoppingFocus? = nil, reveal: @escaping (String) -> Void = { _ in }) {
        source = CartRecipe(recipe)
        items = recipe.ingredients
        self.servings = servings
        scale = Double(servings) / Double(max(1, recipe.servings))
        self.pantry = pantry
        weekShopping = false
        self.signIn = signIn
        self.openCart = openCart
        self.reportCost = reportCost
        self.focus = focus
        self.reveal = reveal
    }

    init(shoppingDay: WeeklyPlan.PurchaseDay, title: String, signIn: @escaping () -> Void, openCart: @escaping () -> Void) {
        source = CartRecipe(id: "week-shopping-\(shoppingDay.day)", title: title)
        items = shoppingDay.items.map { Ingredient(name: $0.name, amount: $0.requiredAmount, unit: $0.unit, key: $0.id) }
        servings = 1
        scale = 1
        pantry = []
        weekShopping = true
        self.signIn = signIn
        self.openCart = openCart
        reportCost = nil
        focus = nil
        reveal = { _ in }
    }

    @State private var catalogContext: CatalogContext?
    @State private var lookups: [Int: Lookup] = [:]
    @State private var amounts: [ProductKey: Int] = [:]
    @State private var retry = 0
    @State private var saving = false
    @State private var message = ""
    @State private var failedToAdd = false
    @State private var focusHandled = false
    @AccessibilityFocusState private var focusedIngredient: Int?

    private var context: CatalogContext {
        CatalogContext(shop: model.shop, address: model.storeConnected ? model.addressID : nil,
                       servings: servings, allergies: model.settings.kitchen.allergies)
    }

    private var shoppingItems: [Ingredient] {
        let atHome = Set(pantry.map(normalizedName))
        var positions: [String: Int] = [:]
        var grouped: [Ingredient] = []
        for item in items {
            let name = normalizedName(item.name)
            if atHome.contains(name) { continue }
            let key = name + "|" + normalizedName(item.unit)
            if let index = positions[key] {
                let previous = grouped[index]
                grouped[index] = Ingredient(name: previous.name, amount: previous.amount + item.amount,
                                          unit: previous.unit, key: previous.key)
            } else {
                positions[key] = grouped.count
                grouped.append(item)
            }
        }
        return grouped
    }

    private var costEstimate: RecipeCostEstimate? {
        guard reportCost != nil else { return nil }
        let items = shoppingItems
        guard !items.isEmpty else { return .init(amount: 0, note: "Все продукты уже есть.") }
        guard model.storeConnected else { return .init(note: "Подключи \(model.shop.name), чтобы проверить наличие и цены.") }
        guard context.address != nil else { return .init(note: "Выбери адрес доставки.") }
        guard catalogContext == context, lookups.count == items.count else {
            return .init(note: "Проверяем цены на все ингредиенты…")
        }
        let products = items.indices.map { lookups[$0]?.products ?? [] }
        guard let total = WeeklyEngine.priceEstimate(items, options: products)?.amount else {
            return .init(note: "Пока нет цены на каждый ингредиент по этому адресу.")
        }
        return .init(amount: total, note: "Минимальная закупка целыми упаковками и на развес, без доставки.")
    }

    /// The recipe's full shopping checklist for the cart. The cart hides the items already added.
    private var purchaseReminders: [CartMissingIngredient]? {
        guard !weekShopping, catalogContext == context, context.address != nil,
              model.cartAssociations.values.contains(where: { $0.recipes.contains(where: { $0.id == source.id }) })
              || model.cartRecipeReminders[source.id] != nil else { return nil }
        let prior = model.cartRecipeReminders[source.id]?.items ?? []
        return shoppingItems.enumerated().map { index, item in
            let previous = prior.first { $0.name == item.name }
            var productIDs = previous?.productIDs ?? []
            let availability: CartMissingIngredient.Availability
            if case .results(let options) = lookups[index] {
                availability = options.products.isEmpty ? .outside : .available
                productIDs += options.products.map(\.id).filter { !productIDs.contains($0) }
            } else {
                // The search is still running or failed: keep what is already known.
                availability = previous?.availability ?? (previous == nil ? .check : .outside)
            }
            return CartMissingIngredient(id: index, name: item.name, amount: item.measure(scale: scale),
                                         availability: availability, productIDs: productIDs)
        }
    }

    /// Where to scroll when the recipe was opened from the cart; nil while the products are still loading.
    private var revealTarget: String? {
        guard let focus, !focusHandled else { return nil }
        if let index = focus.ingredientID, shoppingItems.indices.contains(index) {
            if model.storeConnected, context.address != nil {
                return catalogContext == context ? Self.ingredientID(index) : nil
            }
            if model.storeBusy { return nil }
        }
        return Self.panelID
    }

    private func normalizedName(_ value: String) -> String {
        value.lowercased().replacingOccurrences(of: "ё", with: "е")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }

    var body: some View {
        let search = Search(context: context, retry: retry)
        VStack(alignment: .leading, spacing: 10) {
            Text(model.shop.name + (weekShopping ? " · покупки на неделю" : " · товары к рецепту"))
                .textCase(.uppercase)
                .tracking(0.55)
                .font(RecipeStyle.font(11, relativeTo: .caption, weight: .semibold))
                .foregroundStyle(RecipeStyle.accent)
            Text(weekShopping ? source.title : "Собери корзину")
                .font(RecipeStyle.font(23, relativeTo: .title2, weight: .semibold))
                .foregroundStyle(RecipeStyle.ink)
                .accessibilityAddTraits(.isHeader)
            Text(shoppingItems.isEmpty
                 ? "Все ингредиенты рецепта уже есть в твоём списке продуктов."
                 : "Выбери товар и количество. Товар сразу появится в корзине.")
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.muted)
            ShopPicker()
                .disabled(saving)
            Text(model.storeConnected ? "Магазин подключён" : "Магазин ещё не подключён")
                .font(RecipeStyle.font(13, relativeTo: .footnote))
                .foregroundStyle(model.storeConnected ? RecipeStyle.success : RecipeStyle.muted)

            if model.storeConnected {
                connectedStore
            } else if model.storeBusy {
                ProgressView("Подключаю магазин…")
                    .font(RecipeStyle.font(13, relativeTo: .footnote))
            } else {
                Button("Войти в \(model.shop.name)", action: signIn)
                    .buttonStyle(StoreButtonStyle(prominent: true))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A section of the recipe under a divider, not another box inside the recipe card.
        .padding(.top, 20)
        .overlay(alignment: .top) { RecipeRule() }
        .id(Self.panelID)
        .task(id: search) { await load(search.context) }
        .task(id: revealTarget) { await revealFocus() }
        .onChange(of: costEstimate, initial: true) { _, value in
            if let value { reportCost?(value) }
        }
        .onChange(of: purchaseReminders, initial: true) { _, value in
            if let value { model.updateCartReminder(source, items: value, servings: servings) }
        }
    }

    private func revealFocus() async {
        guard let target = revealTarget else { return }
        // Let the recipe finish its layout before scrolling.
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, target == revealTarget else { return }
        reveal(target)
        if target != Self.panelID { focusedIngredient = focus?.ingredientID }
        focusHandled = true
    }

    private var connectedStore: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.addresses.isEmpty {
                Text("Добавь адрес доставки в аккаунте магазина.")
                    .font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.muted)
                Link("Открыть \(model.shop.name)", destination: model.shop.site)
                    .buttonStyle(StoreButtonStyle())
            } else {
                addressControls
            }
            if context.address != nil, catalogContext == context, !shoppingItems.isEmpty {
                VStack(alignment: .leading, spacing: 13) {
                    if lookups.count < shoppingItems.count {
                        ProgressView("Ищу товары по адресу…")
                            .font(RecipeStyle.font(13, relativeTo: .footnote))
                    }
                    ForEach(Array(shoppingItems.enumerated()), id: \.offset) { index, item in
                        ingredientGroup(item, index: index)
                    }
                    if lookups.values.contains(where: { if case .failed = $0 { return true }; return false }) {
                        Button("Повторить поиск") { retry += 1 }
                            .buttonStyle(StoreButtonStyle())
                            .disabled(saving || lookups.count < shoppingItems.count)
                    }
                }
            }
            if !message.isEmpty {
                Text(message)
                    .font(RecipeStyle.font(13, relativeTo: .footnote))
                    .foregroundStyle(failedToAdd ? RecipeStyle.error : RecipeStyle.success)
            }
            if model.shop == .zovq {
                Text("Zovq показывает наличие для адреса доставки по умолчанию. Развесные товары продаются целыми килограммами.")
                    .font(RecipeStyle.font(12, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
            }
            Text("Наличие и итоговую стоимость магазин проверяет по адресу. При аллергии проверь состав и предупреждения на упаковке.")
                .font(RecipeStyle.font(12, relativeTo: .footnote))
                .foregroundStyle(RecipeStyle.muted)
        }
    }

    private var addressControls: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Адрес для проверки наличия")
                .font(RecipeStyle.font(12, relativeTo: .footnote))
                .foregroundStyle(RecipeStyle.muted)
            AddressPicker()
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(RecipeStyle.ink)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 9))
                .disabled(saving)
            if model.addressID != nil {
                Button("Открыть корзину", action: openCart)
                .buttonStyle(StoreButtonStyle())
                .disabled(saving)
            }
        }
    }

    private func ingredientGroup(_ item: Ingredient, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(RecipeStyle.line).frame(height: 1).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.name)
                    .font(RecipeStyle.font(15, relativeTo: .subheadline, weight: .semibold))
                    .foregroundStyle(RecipeStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusedIngredient, equals: index)
                Spacer(minLength: 0)
                Text(item.measure(scale: scale))
                    .font(RecipeStyle.font(13, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
                    .fixedSize(horizontal: true, vertical: false)
            }
            switch lookups[index] {
            case .results(let options):
                if let hint = options.hint, !hint.isEmpty {
                    Text(hint).font(RecipeStyle.font(12, relativeTo: .footnote)).foregroundStyle(RecipeStyle.muted)
                } else if options.products.isEmpty {
                    Text("Подходящих товаров пока нет.").font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.muted)
                    if let reference = WeeklyEngine.referenceCost(item, scale: scale), reference > 0 {
                        Text("По справочной цене закупка обойдётся примерно в " + money(reference) + ".")
                            .font(RecipeStyle.font(12, relativeTo: .footnote)).foregroundStyle(RecipeStyle.muted)
                    }
                }
                ForEach(options.products) { product in
                    let key = ProductKey(ingredient: index, product: product.id)
                    let added = model.cartAssociations[product.id]?
                        .includesIngredient(index, name: item.name, for: source.id, matches: true) == true
                    ProductOptionCard(product: product,
                                      quantity: Binding(get: { amounts[key] ?? product.quantity },
                                                        set: { amounts[key] = $0 }),
                                      added: added) {
                        Task { await add(product, amount: amounts[key] ?? product.quantity, ingredient: index) }
                    }
                    .disabled(saving || model.adjustingCart)
                }
            case .failed(let error):
                Text(error).font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.error)
            case nil:
                Text("Ищу варианты…").font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.muted)
            }
        }
        .id(Self.ingredientID(index))
    }

    private func load(_ requested: CatalogContext) async {
        guard !Task.isCancelled, requested == context else { return }
        if catalogContext != requested {
            catalogContext = requested
            lookups = [:]
            amounts = [:]
            message = ""
        }
        guard requested.address != nil else { return }
        let items = shoppingItems
        let missing = items.indices.filter { index in
            if case .results = lookups[index] { return false }
            lookups.removeValue(forKey: index)
            return true
        }
        await withTaskGroup(of: (Int, Lookup).self) { group in
            var queue = missing.makeIterator()
            func enqueue() {
                guard let index = queue.next() else { return }
                group.addTask { @MainActor in
                    do {
                        let response = try await model.choices(items[index], title: source.title, scale: scale)
                        return (index, .results(response))
                    } catch {
                        return (index, .failed(error.localizedDescription))
                    }
                }
            }
            for _ in 0..<min(3, missing.count) { enqueue() }
            for await (index, result) in group {
                guard !Task.isCancelled, context == requested else { group.cancelAll(); return }
                lookups[index] = result
                enqueue()
            }
        }
    }

    private func add(_ product: ProductOption, amount: Int, ingredient: Int) async {
        let current = context
        guard !saving, catalogContext == current, let address = current.address else { return }
        saving = true
        failedToAdd = false
        message = "Добавляю товар…"
        defer { saving = false }
        do {
            try await model.add(product, quantity: product.orderQuantity(amount), address: address,
                                source: source, ingredient: ingredient,
                                ingredientName: shoppingItems.indices.contains(ingredient) ? shoppingItems[ingredient].name : nil)
            guard context == current else { return }
            message = "Добавлено в корзину · " + product.name
        } catch {
            guard context == current else { return }
            failedToAdd = true
            message = product.name + " · " + error.localizedDescription
            if (error as? ServiceError)?.status == 409 {
                for (position, lookup) in lookups {
                    guard case .results(let options) = lookup else { continue }
                    let remaining = options.products.filter { !model.isUnavailable($0, address: address) }
                    let hint = remaining.isEmpty ? "Магазин не подтвердил наличие по этому адресу." : options.hint
                    lookups[position] = .results(.init(products: remaining, hint: hint))
                }
            }
        }
    }

}

private struct ProductOptionCard: View {
    let product: ProductOption
    @Binding var quantity: Int
    let added: Bool
    var select: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var purchase: Int { product.orderQuantity(quantity) }
    private var quantityLabel: String { product.isKilogram ? "Вес в граммах" : "Количество упаковок" }
    private var unit: String { product.isKilogram ? "г" : "уп." }
    private var canDecrease: Bool { purchase > product.minimum }
    private var canIncrease: Bool { product.orderQuantity(purchase + product.step) > purchase }

    private func change(_ direction: Int) {
        quantity = product.orderQuantity(max(product.minimum, purchase + direction * product.step))
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if !typeSize.isAccessibilitySize { ProductThumbnail(url: product.photo, size: 51) }
            VStack(alignment: .leading, spacing: 4) {
                Text(product.name)
                    .font(RecipeStyle.font(14))
                    .foregroundStyle(RecipeStyle.ink)
                Text(money(product.price) + (product.isKilogram ? " за кг" : " за упаковку"))
                    .font(RecipeStyle.font(14, weight: .bold))
                    .foregroundStyle(RecipeStyle.accent)
                if product.isKilogram || !product.knownQuantity {
                    Text(product.isKilogram
                         ? "Вес в граммах · минимум \(product.minimum) г, шаг \(product.step) г"
                         : "Проверь размер упаковки")
                        .font(RecipeStyle.font(11, relativeTo: .caption))
                        .foregroundStyle(RecipeStyle.muted)
                }
                Text("За \(purchase) " + (product.isKilogram ? "г" : "уп.") + " · " + money(product.cost(purchase)))
                    .font(RecipeStyle.font(12, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
                controls.padding(.top, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .modifier(RecipeOutline(surface: added ? RecipeStyle.productSelected : RecipeStyle.product,
                                border: added ? RecipeStyle.productSelectedLine : RecipeStyle.line,
                                radius: 12))
    }

    private var controls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
            : AnyLayout(HStackLayout(spacing: 7))
        return layout {
            stepper
            Button {
                quantity = purchase
                select()
            } label: {
                Text(added ? "В корзине" : "В корзину").frame(maxWidth: .infinity)
            }
            .buttonStyle(StoreButtonStyle(selected: added))
            .accessibilityLabel((added ? "В корзине: " : "В корзину: ") + product.name)
        }
        .disabled(added)
    }

    private var stepper: some View {
        HStack(spacing: 0) {
            stepButton("minus", direction: -1, enabled: canDecrease)
            Text("\(purchase) \(unit)")
                .font(RecipeStyle.font(14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(RecipeStyle.ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 2)
            stepButton("plus", direction: 1, enabled: canIncrease)
        }
        .frame(height: 44)
        .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quantityLabel)
        .accessibilityValue("\(purchase) \(unit)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canIncrease { change(1) }
            case .decrement: if canDecrease { change(-1) }
            @unknown default: break
            }
        }
    }

    private func stepButton(_ symbol: String, direction: Int, enabled: Bool) -> some View {
        Button { change(direction) } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(RecipeStyle.accentInk)
                .frame(width: 36, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}
