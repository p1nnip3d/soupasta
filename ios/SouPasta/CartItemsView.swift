import SwiftUI

struct CartRecipe: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let artKey: String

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
}

struct CartItemsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let cart: StoreCart
    var openRecipe: (Recipe) -> Void
    @State private var message = ""

    private enum Group: Hashable {
        case recipe(CartRecipe), shared, other

        var title: String {
            switch self {
            case .recipe(let recipe): recipe.title
            case .shared: "Для нескольких рецептов"
            case .other: "Другие покупки"
            }
        }
    }

    private var groups: [(Group, [StoreCart.Line])] {
        var groups = [(Group, [StoreCart.Line])]()
        var shared = [StoreCart.Line]()
        var other = [StoreCart.Line]()
        for line in cart.items {
            let recipes = model.cartAssociations[line.id]?.recipes ?? []
            if recipes.count > 1 { shared.append(line) }
            else if let recipe = recipes.first {
                let group = Group.recipe(recipe)
                if let index = groups.firstIndex(where: { $0.0 == group }) {
                    groups[index].1.append(line)
                } else { groups.append((group, [line])) }
            } else { other.append(line) }
        }
        if !shared.isEmpty { groups.append((.shared, shared)) }
        if !other.isEmpty { groups.append((.other, other)) }
        return groups
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if cart.items.isEmpty {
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
                    if case .recipe(let reference) = group, let recipe = model.cartRecipe(reference.id) {
                        Button("Открыть рецепт", systemImage: "arrow.right") { openRecipe(recipe) }
                            .buttonStyle(StoreButtonStyle())
                    }
                    ForEach(lines) { line in productCard(line, shared: group == .shared) }
                }
                .padding(12)
                .modifier(RecipeOutline(radius: 16))
            }
            if !message.isEmpty { Text(message).foregroundStyle(RecipeStyle.error) }
            if cart.total != nil || cart.deliveryFee != nil { summary }
        }
        .font(RecipeStyle.font(14, relativeTo: .subheadline))
        .foregroundStyle(RecipeStyle.ink)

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

    private func productCard(_ line: StoreCart.Line, shared: Bool) -> some View {
        let association = model.cartAssociations[line.id]
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            ProductThumbnail(url: association?.photo ?? line.photo, size: 62)
            VStack(alignment: .leading, spacing: 4) {
                Text(line.name).fontWeight(.semibold)
                if let cost = line.cost {
                    Text(money(cost)).fontWeight(.bold).foregroundStyle(RecipeStyle.accentInk)
                }
                quantityControls(line)
                if shared, let recipes = association?.recipes {
                    Text("К рецептам: " + recipes.map(\.title).joined(separator: " · "))
                        .font(RecipeStyle.font(12, relativeTo: .footnote))
                        .foregroundStyle(RecipeStyle.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        }
        .padding(8)
        .modifier(RecipeOutline(surface: RecipeStyle.product, radius: 12))
    }
    private func quantityControls(_ line: StoreCart.Line) -> some View {
        HStack(spacing: 5) {
            quantityButton(line, change: -1)
            Text(line.amount).monospacedDigit()
                .font(RecipeStyle.font(13, relativeTo: .footnote, weight: .semibold))
                .fixedSize()
            quantityButton(line, change: 1)
        }
        .disabled(model.adjustingCart)
    }

    private func quantityButton(_ line: StoreCart.Line, change: Int) -> some View {
        Button {
            Task {
                message = ""
                do { try await model.adjustQuantity(line, change: change) }
                catch { message = error.localizedDescription }
            }
        } label: {
            Image(systemName: change > 0 ? "plus" : "minus")
                .font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44)
                .modifier(RecipeOutline(surface: RecipeStyle.control, radius: 9))
        }
        .buttonStyle(.plain)
        .foregroundStyle(RecipeStyle.accentInk)
        .accessibilityLabel((change > 0 ? "Увеличить количество: " : "Уменьшить количество: ") + line.name)
        .disabled(model.nextQuantity(line, change: change) == nil)
        .opacity(model.nextQuantity(line, change: change) == nil ? 0.45 : 1)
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
