import SwiftUI

struct RecipeTile: View {
    let recipe: Recipe

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RecipeArt(recipe: recipe)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title).font(.headline)
                Text(recipe.description).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                Label("\(recipe.time) мин", systemImage: "clock")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }
}

private struct RecipeArt: View {
    let recipe: Recipe

    var body: some View {
        if let asset {
            Image(asset).resizable().interpolation(.none).scaledToFit()
        } else {
            Image(systemName: "fork.knife").foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary, in: .rect(cornerRadius: 12))
        }
    }

    private var asset: String? {
        let title = recipe.title.lowercased()
        let names = [
            ("паст", title.contains("лосос") ? "SalmonPasta" : "Pasta"),
            ("бутерброд", "Sandwich"), ("тост", "Sandwich"), ("рамен", "Ramen"),
            ("греч", "Buckwheat"), ("салат", "Salad"), ("суп", "Soup"),
            ("омлет", "Omelet"), ("лосос", "Salmon"), ("блин", "Pancakes"),
            ("куриц", "Chicken"), ("торт", "Cake"), ("рис ", "Rice")
        ]
        return names.first { title.contains($0.0) }?.1
    }
}

struct RecipesView: View {
    let title: String
    let recipes: [Recipe]
    let emptyTitle: String
    let emptyCopy: String

    var body: some View {
        List {
            Section {
                if recipes.isEmpty {
                    ContentUnavailableView(emptyTitle, systemImage: "book", description: Text(emptyCopy))
                        .listRowBackground(Color.clear)
                }
                ForEach(recipes) { recipe in
                    NavigationLink(value: Route.recipe(recipe)) { RecipeTile(recipe: recipe) }
                }
            } header: {
                Text(title).font(.largeTitle.bold()).textCase(nil).foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                if model.history.isEmpty {
                    ContentUnavailableView("История пока пуста", systemImage: "clock",
                                           description: Text("Здесь появятся рецепты, которые ты соберёшь на главной."))
                }
                if !model.historyNote.isEmpty {
                    Text(model.historyNote).font(.footnote).foregroundStyle(.secondary)
                }
            }
            ForEach(model.history) { entry in
                Section {
                    ForEach(entry.recipes) { recipe in
                        NavigationLink(value: Route.recipe(recipe)) { RecipeTile(recipe: recipe) }
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.request.text).font(.headline).textCase(nil).foregroundStyle(.primary)
                        Text(entry.date, format: .dateTime.day().month().hour().minute()).font(.caption)
                    }
                }
            }
        }
        .navigationTitle("История")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.syncHistory() }
        .task { await model.syncHistory() }
    }
}

struct RecipeView: View {
    @Environment(AppModel.self) private var model
    let recipe: Recipe
    var connectStore: () -> Void
    @State private var servings = 2

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(recipe.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text(recipe.description).foregroundStyle(.secondary)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 15) { time; difficulty }
                        VStack(alignment: .leading) { time; difficulty }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    if recipe.source != nil && recipe.source != "local" {
                        Label("Сгенерировано ИИ", systemImage: "sparkle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
                if !model.settings.kitchen.allergies.isEmpty {
                    Label("Перед готовкой проверь ингредиенты, состав и предупреждения о следах аллергенов на упаковках.",
                          systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            Section("Ингредиенты") {
                Stepper("Порций: \(servings)", value: $servings, in: 1...8)
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, item in
                    LabeledContent(item.name, value: item.measure(scale: Double(servings) / Double(max(1, recipe.servings))))
                }
            }

            if let steps = recipe.prepSteps, !steps.isEmpty {
                Section("Подготовка продуктов") { stepRows(steps) }
            }
            Section("Как приготовить") { stepRows(recipe.steps) }

            Section("Покупки в Yerevan City") {
                if model.storeConnected {
                    NavigationLink("Подобрать продукты") { RecipeShoppingView(recipe: recipe, servings: servings) }
                } else {
                    Button("Войти в Yerevan City", systemImage: "cart", action: connectStore)
                }
            }
        }
        .navigationTitle("Рецепт")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(model.isFavorite(recipe) ? "Убрать из сохранённого" : "Сохранить",
                       systemImage: model.isFavorite(recipe) ? "heart.fill" : "heart") {
                    model.toggleFavorite(recipe)
                }
                .labelStyle(.iconOnly)
            }
        }
        .onAppear { servings = min(8, max(1, recipe.servings)) }
    }

    private var time: some View { Label("\(recipe.time) мин", systemImage: "clock") }
    private var difficulty: some View { Label(recipe.difficulty, systemImage: "fork.knife") }

    private func stepRows(_ steps: [String]) -> some View {
        ForEach(Array(steps.enumerated()), id: \.offset) { index, text in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text((index + 1).formatted()).font(.callout.bold()).foregroundStyle(Color.accentColor)
                Text(text)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
