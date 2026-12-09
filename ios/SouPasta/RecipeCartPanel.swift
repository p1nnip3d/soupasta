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
        let address: Int?
        let servings: Int
        let allergies: [String]
    }

    private struct Search: Equatable {
        let context: CatalogContext
        let retry: Int
    }

    private struct ProductKey: Hashable {
        let ingredient: Int
        let product: Int
    }

    @Environment(AppModel.self) private var model
    let recipe: Recipe
    let servings: Int
    let pantry: [String]
    let signIn: () -> Void
    let openRecipe: (Recipe) -> Void
    let reportCost: (RecipeCostEstimate) -> Void

    @State private var catalogContext: CatalogContext?
    @State private var lookups: [Int: Lookup] = [:]
    @State private var selected: [Int: Int] = [:]
    @State private var amounts: [ProductKey: Int] = [:]
    @State private var retry = 0
    @State private var saving = false
    @State private var message = ""
    @State private var failedToAdd = false
    @State private var showsCart = false
    @State private var loadingCart = false
    @State private var cartError = ""

    private var context: CatalogContext {
        CatalogContext(address: model.storeConnected ? model.addressID : nil,
                       servings: servings, allergies: model.settings.kitchen.allergies)
    }

    private var shoppingItems: [Ingredient] {
        let atHome = Set(pantry.map(normalizedName))
        var positions: [String: Int] = [:]
        var items: [Ingredient] = []
        for item in recipe.ingredients {
            let name = normalizedName(item.name)
            if atHome.contains(name) { continue }
            let key = name + "|" + normalizedName(item.unit)
            if let index = positions[key] {
                let previous = items[index]
                items[index] = Ingredient(name: previous.name, amount: previous.amount + item.amount,
                                          unit: previous.unit, key: previous.key)
            } else {
                positions[key] = items.count
                items.append(item)
            }
        }
        return items
    }

    private var costEstimate: RecipeCostEstimate {
        let items = shoppingItems
        guard !items.isEmpty else { return .init(amount: 0, note: "Все продукты уже есть.") }
        guard model.storeConnected else { return .init(note: "Подключи Yerevan City, чтобы увидеть цены.") }
        guard context.address != nil else { return .init(note: "Выбери адрес доставки, чтобы увидеть цены.") }
        guard catalogContext == context, lookups.count == items.count else {
            return .init(note: "Проверяю цены по выбранному адресу…")
        }
        let prices = items.indices.compactMap { index in
            lookups[index]?.products.filter(\.knownQuantity)
                .map { $0.cost($0.quantity) }.filter { $0.isFinite && $0 > 0 }.min()
        }
        guard !prices.isEmpty else { return .init(note: "Для этого адреса пока нет подходящих товаров с известным количеством.") }
        let note = prices.count == items.count
            ? "Стоимость упаковок и весовых товаров, без доставки."
            : "Только \(prices.count) из \(items.count) позиций, без доставки."
        return .init(amount: prices.reduce(0, +), note: note)
    }

    private func normalizedName(_ value: String) -> String {
        value.lowercased().replacingOccurrences(of: "ё", with: "е")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }

    var body: some View {
        let search = Search(context: context, retry: retry)
        VStack(alignment: .leading, spacing: 10) {
            Text("Yerevan City · товары к рецепту")
                .textCase(.uppercase)
                .tracking(0.55)
                .font(RecipeStyle.font(11, relativeTo: .caption, weight: .semibold))
                .foregroundStyle(RecipeStyle.accent)
            Text("Собери корзину")
                .font(RecipeStyle.font(23, relativeTo: .title2, weight: .semibold))
                .foregroundStyle(RecipeStyle.ink)
                .accessibilityAddTraits(.isHeader)
            Text(shoppingItems.isEmpty
                 ? "Все ингредиенты рецепта уже есть в твоём списке продуктов."
                 : "Выбери подходящий вариант для каждого продукта и добавь отмеченное в корзину.")
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.muted)
            Text(model.storeConnected ? "Магазин подключён" : "Магазин ещё не подключён")
                .font(RecipeStyle.font(13, relativeTo: .footnote))
                .foregroundStyle(model.storeConnected ? RecipeStyle.success : RecipeStyle.muted)

            if model.storeConnected {
                connectedStore
            } else if model.storeBusy {
                ProgressView("Подключаю магазин…")
                    .font(RecipeStyle.font(13, relativeTo: .footnote))
            } else {
                Button("Войти в Yerevan City", action: signIn)
                    .buttonStyle(StoreButtonStyle(prominent: true))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .modifier(RecipeOutline(surface: RecipeStyle.purchase, border: RecipeStyle.purchaseLine, radius: 17))
        .task(id: search) { await load(search.context) }
        .onChange(of: costEstimate, initial: true) { _, value in reportCost(value) }
    }

    private var connectedStore: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.addresses.isEmpty {
                Text("Добавь адрес доставки в аккаунте магазина.")
                    .font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.muted)
                Link("Открыть Yerevan City", destination: URL(string: "https://yerevan-city.am/")!)
                    .buttonStyle(StoreButtonStyle())
            } else {
                addressControls
                if showsCart { cartPreview }
            }
            if context.address != nil, catalogContext == context, !shoppingItems.isEmpty {
                VStack(alignment: .leading, spacing: 13) {
                    if lookups.count < shoppingItems.count {
                        ProgressView("Ищу товары для рецепта…")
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
                if !selected.isEmpty {
                    Button {
                        Task { await addSelected() }
                    } label: {
                        Text(saving ? "Добавляю…" : "Добавить выбранное (\(selected.count)) в корзину")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(StoreButtonStyle(prominent: true))
                    .disabled(saving)
                }
            }
            if !message.isEmpty {
                Text(message)
                    .font(RecipeStyle.font(13, relativeTo: .footnote))
                    .foregroundStyle(failedToAdd ? RecipeStyle.error : RecipeStyle.success)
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
                Button(showsCart ? "Скрыть корзину" : "Показать корзину") {
                    showsCart.toggle()
                    if showsCart { Task { await refreshCart() } }
                }
                .buttonStyle(StoreButtonStyle())
                .disabled(saving)
            }
        }
    }

    private var cartPreview: some View {
        VStack(alignment: .leading, spacing: 7) {
            if loadingCart { ProgressView("Загружаю корзину…") }
            if !cartError.isEmpty {
                Text(cartError).foregroundStyle(RecipeStyle.error)
            } else if let cart = model.cart {
                CartItemsView(cart: cart, openRecipe: { if $0.id != recipe.id { openRecipe($0) } })
            }
        }
        .font(RecipeStyle.font(13, relativeTo: .footnote))
        .foregroundStyle(RecipeStyle.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 10))
    }

    private func ingredientGroup(_ item: Ingredient, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(RecipeStyle.line).frame(height: 1).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.name)
                    .font(RecipeStyle.font(15, relativeTo: .subheadline, weight: .semibold))
                    .foregroundStyle(RecipeStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(item.measure(scale: Double(servings) / Double(max(1, recipe.servings))))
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
                }
                ForEach(options.products) { product in
                    let key = ProductKey(ingredient: index, product: product.id)
                    ProductOptionCard(product: product,
                                      quantity: Binding(get: { amounts[key] ?? product.quantity },
                                                        set: { amounts[key] = $0 }),
                                      selected: selected[index] == product.id) {
                        if selected[index] == product.id { selected.removeValue(forKey: index) }
                        else { selected[index] = product.id }
                    }
                    .disabled(saving)
                }
            case .failed(let error):
                Text(error).font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.error)
            case nil:
                Text("Ищу варианты…").font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.muted)
            }
        }
    }

    private func load(_ requested: CatalogContext) async {
        guard !Task.isCancelled, requested == context else { return }
        if catalogContext != requested {
            catalogContext = requested
            lookups = [:]
            selected = [:]
            amounts = [:]
            message = ""
            showsCart = false
            cartError = ""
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
                        let response = try await model.choices(items[index], recipe: recipe, servings: requested.servings)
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

    private func addSelected() async {
        let current = context
        guard !saving, catalogContext == current, let address = current.address else { return }
        let products = selected.keys.sorted().compactMap { index -> (Int, ProductOption, Int)? in
            guard let id = selected[index],
                  let product = lookups[index]?.products.first(where: { $0.id == id }) else { return nil }
            let key = ProductKey(ingredient: index, product: id)
            return (index, product, product.orderQuantity(amounts[key] ?? product.quantity))
        }
        guard !products.isEmpty else { return }
        saving = true
        failedToAdd = false
        message = ""
        defer { saving = false }
        var added = 0
        var failures: [String] = []
        for (index, product, quantity) in products {
            guard context == current else { return }
            do {
                try await model.add(product, quantity: quantity, address: address, recipe: recipe)
                guard context == current else { return }
                selected.removeValue(forKey: index)
                added += 1
            } catch {
                guard context == current else { return }
                failures.append(product.name + " — " + error.localizedDescription)
                if (error as? ServiceError)?.status == 409 {
                    selected.removeValue(forKey: index)
                    for (position, lookup) in lookups {
                        if case .results(let options) = lookup {
                            let remaining = options.products.filter { !model.isUnavailable($0, address: address) }
                            let hint = remaining.isEmpty ? "Магазин не подтвердил наличие по этому адресу." : options.hint
                            lookups[position] = .results(.init(products: remaining, hint: hint))
                        }
                    }
                }
            }
        }
        guard catalogContext == current else { return }
        failedToAdd = !failures.isEmpty
        message = ((added > 0 ? ["Добавлено товаров: \(added)."] : []) + failures).joined(separator: " ")
        if showsCart, added > 0 { await refreshCart() }
    }

    private func refreshCart() async {
        guard !loadingCart else { return }
        loadingCart = true
        cartError = ""
        defer { loadingCart = false }
        do { try await model.refreshCart() }
        catch { cartError = error.localizedDescription }
    }
}

private struct ProductOptionCard: View {
    let product: ProductOption
    @Binding var quantity: Int
    let selected: Bool
    var select: () -> Void
    @FocusState private var editing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var purchase: Int { product.orderQuantity(quantity) }
    private var quantityLabel: String { product.isKilogram ? "Вес в граммах" : "Количество упаковок" }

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
                Text(product.isKilogram
                     ? "Вес в граммах · минимум \(product.minimum) г, шаг \(product.step) г"
                     : product.knownQuantity ? "Количество упаковок" : "Проверь размер упаковки")
                    .font(RecipeStyle.font(11, relativeTo: .caption))
                    .foregroundStyle(RecipeStyle.muted)
                Text("За \(purchase) " + (product.isKilogram ? "г" : "уп.") + " · " + money(product.cost(purchase)))
                    .font(RecipeStyle.font(12, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
                controls.padding(.top, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .modifier(RecipeOutline(surface: selected ? RecipeStyle.productSelected : RecipeStyle.product,
                                border: selected ? RecipeStyle.productSelectedLine : RecipeStyle.line,
                                radius: 12))
    }

    private var controls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
            : AnyLayout(HStackLayout(spacing: 7))
        return layout {
            TextField(quantityLabel, value: $quantity, format: .number.grouping(.never))
                .keyboardType(.numberPad)
                .focused($editing)
                .textFieldStyle(.plain)
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.ink)
                .padding(.horizontal, 8)
                .frame(width: typeSize.isAccessibilitySize ? nil : 70, height: 44)
                .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 9))
                .accessibilityLabel(quantityLabel)
            Button {
                quantity = purchase
                editing = false
                select()
            } label: {
                Text(selected ? "Выбрано" : "Выбрать").frame(maxWidth: .infinity)
            }
            .buttonStyle(StoreButtonStyle(selected: selected))
            .accessibilityLabel(selected ? "Снять выбор: " + product.name : "Выбрать: " + product.name)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}
