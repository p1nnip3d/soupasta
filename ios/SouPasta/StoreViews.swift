import SwiftUI

struct CartView: View {
    @Environment(AppModel.self) private var model
    @State private var error = ""
    @State private var loading = false
    var signIn: () -> Void

    var body: some View {
        List {
            Section {
                if model.storeConnected {
                    if model.addresses.isEmpty {
                        Text("Добавь адрес доставки в аккаунте магазина.")
                        Link("Открыть Yerevan City", destination: URL(string: "https://yerevan-city.am/")!)
                    } else {
                        AddressPicker()
                        if loading { ProgressView("Загружаю корзину…") }
                        if let cart = model.cart, cart.items.isEmpty { Text("Корзина пока пуста.") }
                        ForEach(model.cart?.items ?? []) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                Text([item.amount, item.cost.map(money)].compactMap { $0 }.joined(separator: " · "))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            .swipeActions {
                                Button("Убрать", systemImage: "trash", role: .destructive) {
                                    Task {
                                        do { try await model.remove(item) }
                                        catch { self.error = error.localizedDescription }
                                    }
                                }
                            }
                        }
                        if let total = model.cart?.total { LabeledContent("Товары", value: money(total)) }
                    }
                } else {
                    Text("Войди по SMS, чтобы увидеть свои покупки.")
                    Button("Войти в Yerevan City", systemImage: "person.crop.circle", action: signIn)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.secondary) }
            } header: {
                Text("Корзина").font(.largeTitle.bold()).textCase(nil).foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .task(id: model.addressID) { await refresh() }
        .refreshable { await refresh() }
    }

    private func refresh() async {
        guard model.storeConnected, model.addressID != nil else { return }
        error = ""
        loading = true
        defer { loading = false }
        do { try await model.refreshCart() }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

struct AddressPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Picker("Адрес доставки", selection: $model.addressID) {
            ForEach(model.addresses) { address in Text(address.label).tag(Optional(address.id)) }
        }
    }
}

struct StoreSignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var phone = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var working = false
    @State private var message = ""
    var presentedAsSheet = false

    var body: some View {
        Form {
            Section {
                if model.storeConnected {
                    Label("Магазин подключён", systemImage: "checkmark.circle")
                    Button("Выйти из магазина", role: .destructive) {
                        Task { await model.disconnectStore() }
                    }
                } else {
                    if codeSent {
                        TextField("Код из SMS", text: $code)
                            .textContentType(.oneTimeCode).keyboardType(.numberPad)
                        Button("Подтвердить") { run {
                            try await model.confirmSMS(phone.trimmed, code: code.trimmed)
                            code = ""
                            if presentedAsSheet { dismiss() }
                        } }
                        .disabled(code.count < 4 || code.count > 8 || working)
                        Button("Изменить номер") { codeSent = false; code = ""; message = "" }
                            .disabled(working)
                    } else {
                        TextField("+374XXXXXXXX", text: $phone)
                            .textContentType(.telephoneNumber).keyboardType(.phonePad)
                        Button("Запросить код") { run {
                            try await model.requestSMS(phone.trimmed)
                            codeSent = true
                            message = "Код отправлен. Введи его здесь."
                        } }
                        .disabled(phone.trimmed.isEmpty || working)
                    }
                }
                if working { ProgressView() }
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            } footer: {
                Text("Аккаунта Yerevan City достаточно для подбора товаров и покупок.")
            }
        }
        .navigationTitle("Yerevan City")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presentedAsSheet {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
        }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        working = true
        message = ""
        Task {
            defer { working = false }
            do { try await action() }
            catch { message = error.localizedDescription }
        }
    }
}

struct RecipeShoppingView: View {
    struct Purchase {
        let product: ProductOption
        let quantity: Int
    }

    @Environment(AppModel.self) private var model
    let recipe: Recipe
    let servings: Int
    @State private var selected: [Int: Purchase] = [:]
    @State private var added = Set<Int>()
    @State private var saving = false
    @State private var message = ""

    var body: some View {
        List {
            if !model.storeConnected {
                NavigationLink("Войти в Yerevan City") { StoreSignInView() }
            } else {
                Section {
                    if model.addresses.isEmpty {
                        Link("Добавить адрес в Yerevan City", destination: URL(string: "https://yerevan-city.am/")!)
                    } else {
                        AddressPicker()
                    }
                }
                Section("Ингредиенты") {
                    ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { index, ingredient in
                        if added.contains(index) {
                            Label(ingredient.name + " · в корзине", systemImage: "checkmark.circle")
                        } else {
                            NavigationLink {
                                ProductOptionsView(ingredient: ingredient, recipe: recipe, servings: servings, selected: selected[index]) {
                                    selected[index] = $0
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ingredient.name)
                                    if let selection = selected[index] {
                                        Text(selection.product.name).font(.footnote).foregroundStyle(.secondary)
                                    } else {
                                        Text(ingredient.measure(scale: Double(servings) / Double(max(1, recipe.servings))))
                                            .font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .disabled(saving)
                        }
                    }
                }
                if !selected.isEmpty {
                    Section {
                        Button("Добавить выбранное (\(selected.count))", systemImage: "cart.badge.plus") {
                            Task { await addSelected() }
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(model.addressID == nil || saving)
                        LabeledContent("Примерно", value: money(selected.values.reduce(0) { $0 + $1.product.cost($1.quantity) }))
                    }
                }
            }
            if saving { ProgressView("Добавляю…") }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
        }
        .navigationTitle("Покупки по рецепту")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func addSelected() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        message = ""
        do {
            for index in selected.keys.sorted() {
                guard let choice = selected[index] else { continue }
                try await model.add(choice.product, quantity: choice.quantity)
                selected.removeValue(forKey: index)
                added.insert(index)
            }
            message = "Выбранные продукты добавлены в корзину."
        } catch { message = error.localizedDescription }
    }
}

private struct ProductOptionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ingredient: Ingredient
    let recipe: Recipe
    let servings: Int
    let selected: RecipeShoppingView.Purchase?
    var choose: (RecipeShoppingView.Purchase) -> Void
    @State private var products: [ProductOption] = []
    @State private var quantities: [Int: Int] = [:]
    @State private var loading = true
    @State private var message = ""

    var body: some View {
        List {
            if loading { ProgressView("Смотрю каталог…") }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            ForEach(products) { product in
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        if let url = product.photo {
                            AsyncImage(url: url) { image in image.resizable().scaledToFit() }
                            placeholder: { Image(systemName: "basket").foregroundStyle(.secondary) }
                            .frame(width: 48, height: 48)
                            .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(product.name)
                            Text(money(product.price) + (product.isKilogram ? " за кг" : " за упаковку"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Stepper(value: quantity(for: product), in: product.minimum...max(10_000, product.quantity + product.step),
                            step: product.step) {
                        let amount = quantities[product.id] ?? product.quantity
                        LabeledContent(product.isKilogram ? "\(amount) г" : "\(amount) уп.", value: money(product.cost(amount)))
                    }
                    Button("Выбрать") {
                        choose(.init(product: product, quantity: quantities[product.id] ?? product.quantity))
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(ingredient.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func quantity(for product: ProductOption) -> Binding<Int> {
        Binding(get: { quantities[product.id] ?? product.quantity }, set: { quantities[product.id] = $0 })
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let options = try await model.choices(ingredient, recipe: recipe, servings: servings)
            products = options.products
            message = options.hint ?? ""
            if products.isEmpty && message.isEmpty { message = "Подходящих товаров пока нет." }
            if let selected { quantities[selected.product.id] = selected.quantity }
        } catch { if !Task.isCancelled { message = error.localizedDescription } }
    }
}

func money(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0))) + " ֏"
}
