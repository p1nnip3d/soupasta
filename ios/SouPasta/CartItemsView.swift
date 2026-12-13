import SwiftUI

struct CartRecipe: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let artKey: String

    init(id: String, title: String, artKey: String = "plate") {
        self.id = id
        self.title = title
        self.artKey = artKey
    }

    init(_ recipe: Recipe) {
        id = recipe.id
        title = recipe.title
        artKey = recipe.illustrationKey
    }
}

struct CartAssociation: Codable {
    var photo: URL?
    var recipes: [CartRecipe]
    var minimumWeight: Int? = nil
    var weightStep: Int? = nil
    var recipeAmounts: [String: Int]? = nil
    var ingredientIDs: [String: [Int]]? = nil
    /// Which recipe ingredients this product was added for, by name. Positions in the list can shift
    /// when a recipe is updated, names do not.
    var ingredientNames: [String: [String]]? = nil

    static func ingredientKey(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "ё", with: "е").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func attributedQuantity(to recipe: CartRecipe, quantity: Int) -> Int {
        if let amount = recipeAmounts?[recipe.id] {
            let others = (recipeAmounts ?? [:]).filter { $0.key != recipe.id }.values.reduce(0, +)
            return min(amount, max(0, quantity - others))
        }
        return recipes.count == 1 && recipeAmounts == nil ? quantity : 0
    }

    mutating func reconcile(quantity: Int) {
        guard var amounts = recipeAmounts else { return }
        var excess = max(0, amounts.values.reduce(0, +) - quantity)
        for recipe in recipes.reversed() where excess > 0 {
            guard let assigned = amounts[recipe.id] else { continue }
            let decrease = min(excess, assigned)
            amounts[recipe.id] = assigned - decrease
            excess -= decrease
        }
        recipes.removeAll { amounts[$0.id] == 0 }
        recipeAmounts = amounts.filter { $0.value > 0 }
        ingredientIDs = ingredientIDs?.filter { amounts[$0.key] != 0 }
        ingredientNames = ingredientNames?.filter { amounts[$0.key] != 0 }
    }

    /// Whether this product was added for the ingredient. `matches` is used for products added
    /// before ingredients were recorded.
    func includesIngredient(_ id: Int, name: String, for recipeID: String, matches: Bool) -> Bool {
        guard recipes.contains(where: { $0.id == recipeID }) else { return false }
        if let names = ingredientNames?[recipeID] { return names.contains(Self.ingredientKey(name)) }
        return ingredientIDs?[recipeID]?.contains(id) ?? matches
    }
}

struct CartMissingIngredient: Codable, Equatable, Identifiable {
    enum Availability: String, Codable { case available, check, outside }
    let id: Int
    let name: String
    let amount: String
    var availability: Availability?
    var productIDs: [StoreID]?
}

struct CartRecipeReminder: Codable, Equatable {
    let recipe: CartRecipe
    let items: [CartMissingIngredient]
    var servings: Int?
}

struct CartShoppingFocus: Hashable {
    let ingredientID: Int?
    let servings: Int?
}

struct CartItemsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let cart: StoreCart
    var openRecipe: (Recipe, CartShoppingFocus?) -> Void
    @State private var message = ""
    @State private var pendingRemoval: CartRecipe?

    private enum Group: Hashable {
        case recipe(CartRecipe), other

        var title: String {
            switch self {
            case .recipe(let recipe): recipe.title
            case .other: "Другие покупки"
            }
        }
    }

    private var groups: [(Group, [StoreCart.Line])] {
        var groups = [(Group, [StoreCart.Line])]()
        var other = [StoreCart.Line]()
        for line in cart.items {
            let recipes = model.cartAssociations[line.id]?.recipes ?? []
            if recipes.isEmpty { other.append(line) }
            for recipe in recipes {
                let group = Group.recipe(recipe)
                if let index = groups.firstIndex(where: { $0.0 == group }) {
                    groups[index].1.append(line)
                } else { groups.append((group, [line])) }
            }
        }
        for reminder in model.cartRecipeReminders.values.sorted(by: { $0.recipe.title < $1.recipe.title }) {
            if !groups.contains(where: { $0.0 == .recipe(reminder.recipe) }) { groups.append((.recipe(reminder.recipe), [])) }
        }
        if !other.isEmpty { groups.append((.other, other)) }
        return groups
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if groups.isEmpty {
                Text("В корзине пока нет товаров.").foregroundStyle(RecipeStyle.muted)
            }
            ForEach(groups, id: \.0) { group, lines in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        if case .recipe(let recipe) = group {
                            let key = Recipe.artworkKey(for: recipe.title)
                            if key != "plate" {
                                Image(key == "salmon-pasta" ? "SalmonPasta" : key.capitalized)
                                    .resizable().interpolation(.none).scaledToFit()
                                    .padding(4).frame(width: 40, height: 40)
                                    .background(RecipeStyle.accentSoft, in: .rect(cornerRadius: 9))
                                    .accessibilityHidden(true)
                            }
                        }
                        Text(group.title)
                            .font(RecipeStyle.font(16, relativeTo: .headline, weight: .semibold))
                            .accessibilityAddTraits(.isHeader)
                    }
                    if case .recipe(let reference) = group {
                        ViewThatFits(in: .horizontal) {
                            HStack { recipeActions(reference) }
                            VStack(alignment: .leading) { recipeActions(reference) }
                        }
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                            if index > 0 { Divider().overlay(RecipeStyle.line).padding(.leading, typeSize.isAccessibilitySize ? 12 : 68) }
                            switch group {
                            case .recipe(let recipe): productCard(line, recipe: recipe)
                            case .other: productCard(line, recipe: nil)
                            }
                        }
                    }
                    .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 14))
                    if case .recipe(let reference) = group {
                        ingredientReminders(reference)
                        let attributed = cart.items.filter { model.cartAssociations[$0.id]?.recipes.contains(reference) == true }
                        let prices = attributed.compactMap { line -> Double? in
                            guard let association = model.cartAssociations[line.id], let cost = line.cost, line.quantity > 0 else { return nil }
                            let amount = association.attributedQuantity(to: reference, quantity: line.quantity)
                            return amount > 0 ? cost * Double(amount) / Double(line.quantity) : nil
                        }
                        if !prices.isEmpty {
                            LabeledContent(prices.count == attributed.count ? "Товары" : "Товары с ценой",
                                           value: money(prices.reduce(0, +)))
                                .font(RecipeStyle.font(13, relativeTo: .footnote, weight: .semibold))
                                .foregroundStyle(RecipeStyle.accentInk)
                        }
                    }
                }
                .padding(12)
                .modifier(RecipeOutline(radius: 16))
            }
            if !message.isEmpty { Text(message).foregroundStyle(RecipeStyle.error) }
            if cart.total != nil || cart.deliveryFee != nil { summary }
        }
        .font(RecipeStyle.font(14, relativeTo: .subheadline))
        .foregroundStyle(RecipeStyle.ink)
        // Removing a recipe also deletes its products from the store cart, so ask first.
        .confirmationDialog(
            "Убрать «\(pendingRemoval?.title ?? "рецепт")» из корзины?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { reference in
            Button("Убрать рецепт", role: .destructive) {
                Task {
                    message = ""
                    do { try await model.removeRecipeFromCart(reference) }
                    catch { message = error.localizedDescription }
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: { _ in
            Text("Его товары тоже удалятся из корзины \(model.shop.name).")
        }
    }

    @ViewBuilder private func recipeActions(_ reference: CartRecipe) -> some View {
        if let recipe = model.cartRecipe(reference.id) {
            Button("Открыть рецепт", systemImage: "arrow.right") { openRecipe(recipe, nil) }
                .buttonStyle(StoreButtonStyle())
        }
        Button("Убрать рецепт", systemImage: "trash", role: .destructive) { pendingRemoval = reference }
        .buttonStyle(StoreButtonStyle(destructive: true))
        .disabled(model.adjustingCart)
        .accessibilityLabel("Убрать из корзины: " + reference.title)
    }

    @ViewBuilder private func ingredientReminders(_ reference: CartRecipe) -> some View {
        let checklist = model.cartRecipeReminders[reference.id]
        let recipe = model.cartRecipe(reference.id)
        let pending = (checklist?.items ?? []).filter { item in
            !cart.items.contains { line in
                guard let association = model.cartAssociations[line.id],
                      association.recipes.contains(where: { $0.id == reference.id }) else { return false }
                // A product that the store offered for this ingredient counts too.
                return item.productIDs?.contains(line.id) == true
                    || association.includesIngredient(item.id, name: item.name, for: reference.id, matches: false)
            }
        }
        if !pending.isEmpty {
            Text("Ещё не добавлено из рецепта").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
            ForEach(pending) { item in
                let availability = item.availability ?? .outside
                let found = availability == .available
                VStack(alignment: .leading, spacing: 8) {
                    // Name and status on the left, amount on the right; the button gets its own line.
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).fontWeight(.semibold)
                            Text(availability == .outside ? "Купить отдельно"
                                 : found ? "Есть варианты в City" : "Наличие ещё не проверено")
                                .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
                        }
                        Spacer(minLength: 8)
                        Text(item.amount).font(RecipeStyle.font(13)).foregroundStyle(RecipeStyle.muted)
                            .lineLimit(1).fixedSize()
                    }
                    .accessibilityElement(children: .combine)
                    if availability != .outside, let recipe {
                        Button(found ? "Выбрать товар" : "Проверить наличие") {
                            openRecipe(recipe, .init(ingredientID: item.id, servings: checklist?.servings))
                        }
                        .buttonStyle(StoreButtonStyle())
                    }
                }
                .padding(9)
                .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 10))
            }
        }
        if checklist?.servings == nil, let recipe {
            Button("Проверить список продуктов") { openRecipe(recipe, .init(ingredientID: nil, servings: nil)) }
                .buttonStyle(StoreButtonStyle())
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Итого").accessibilityAddTraits(.isHeader)
                Spacer()
                if let total = cart.total, let fee = cart.deliveryFee {
                    Text(money(total + fee)).monospacedDigit()
                }
            }
            .font(RecipeStyle.font(19, relativeTo: .title3, weight: .semibold))
            Rectangle().fill(RecipeStyle.accentLine).frame(height: 1).accessibilityHidden(true)
            if let total = cart.total { LabeledContent("Товары", value: money(total)) }
            if let fee = cart.deliveryFee { LabeledContent("Доставка", value: money(fee)) }
        }
        .foregroundStyle(RecipeStyle.accentInk)
        .padding(15)
        .modifier(RecipeOutline(surface: RecipeStyle.accentSoft, border: RecipeStyle.accentLine, radius: 16))
    }

    private func productCard(_ line: StoreCart.Line, recipe: CartRecipe?) -> some View {
        let association = model.cartAssociations[line.id]
        let assigned = recipe.flatMap { association?.attributedQuantity(to: $0, quantity: line.quantity) } ?? line.quantity
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            if !typeSize.isAccessibilitySize { ProductThumbnail(url: association?.photo ?? line.photo, size: 44) }
            VStack(alignment: .leading, spacing: 2) {
                Text(line.name).fontWeight(.semibold).lineLimit(3)
                if let cost = line.cost, line.quantity > 0, assigned > 0 {
                    Text(money(cost * Double(assigned) / Double(line.quantity)))
                        .font(RecipeStyle.font(13, relativeTo: .footnote, weight: .semibold))
                        .foregroundStyle(RecipeStyle.muted)
                }
                if assigned == 0 {
                    Text("Общее количество · " + line.amount)
                        .font(RecipeStyle.font(12, relativeTo: .footnote))
                        .foregroundStyle(RecipeStyle.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if assigned > 0 { quantityControls(line, assigned: assigned, recipe: recipe) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
    private func quantityControls(_ line: StoreCart.Line, assigned: Int, recipe: CartRecipe?) -> some View {
        HStack(spacing: 0) {
            quantityButton(line, change: -1, recipe: recipe)
            Text(assigned.formatted() + (line.isKilogram ? " г" : " шт.")).monospacedDigit()
                .font(RecipeStyle.font(13, relativeTo: .footnote, weight: .semibold))
                .fixedSize()
            quantityButton(line, change: 1, recipe: recipe)
        }
        .frame(height: 44)
        .modifier(RecipeOutline(surface: RecipeStyle.control, radius: 22))
        .disabled(model.adjustingCart)
    }

    private func quantityButton(_ line: StoreCart.Line, change: Int, recipe: CartRecipe?) -> some View {
        Button {
            Task {
                message = ""
                do { try await model.adjustQuantity(line, change: change, recipe: recipe) }
                catch { message = error.localizedDescription }
            }
        } label: {
            Image(systemName: change > 0 ? "plus" : "minus")
                .font(.footnote.weight(.bold))
                .frame(width: 36, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(RecipeStyle.accentInk)
        .accessibilityLabel((change > 0 ? "Увеличить количество: " : "Уменьшить количество: ") + line.name)
        .disabled(model.nextQuantity(line, change: change, recipe: recipe) == nil)
        .opacity(model.nextQuantity(line, change: change, recipe: recipe) == nil ? 0.45 : 1)
    }
}

struct ProductThumbnail: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            if case .success(let image) = phase {
                image.resizable().scaledToFit().padding(3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(.white)
            } else {
                Image("NavCart").foregroundStyle(RecipeStyle.accent)
            }
        }
        .frame(width: size, height: size)
        .background(RecipeStyle.productImage, in: .rect(cornerRadius: 9))
        .clipShape(.rect(cornerRadius: 9))
        .accessibilityHidden(true)
    }
}
