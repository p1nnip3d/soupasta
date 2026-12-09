import SwiftUI

struct RecipeTile: View {
    let recipe: Recipe
    var featured = false

    var body: some View {
        NavigationLink(value: Route.recipe(recipe)) {
            VStack(spacing: 0) {
                RecipeCover(recipe: recipe)
                    .overlay(alignment: .topLeading) {
                        if featured {
                            Text("На сегодня")
                                .font(RecipeStyle.font(11, relativeTo: .caption, weight: .semibold))
                                .foregroundStyle(RecipeStyle.accentInk)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .modifier(RecipeOutline(radius: 7))
                                .padding(12)
                        }
                    }
                summary
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(recipe.title)
        .accessibilityHint("Открыть рецепт")
        .overlay(alignment: .topTrailing) {
            FavoriteRecipeButton(recipe: recipe)
                .padding(10)
        }
        .modifier(RecipeOutline())
        .shadow(color: .black.opacity(0.04), radius: 5, y: 2)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            RecipeEyebrow(title: recipe.categoryLine)
            Text(recipe.title)
                .font(RecipeStyle.font(22, relativeTo: .title2, weight: .semibold))
                .foregroundStyle(RecipeStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(recipe.description)
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.muted)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            RecipeRule()
                .padding(.top, 7)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    metadata
                    Spacer(minLength: 0)
                    openLabel
                }
                VStack(alignment: .leading, spacing: 6) {
                    metadata
                    openLabel.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .padding(18)
    }

    private var metadata: some View {
        HStack(spacing: 10) {
            meta("\(recipe.time) мин", icon: "RecipeClock")
            meta(recipe.difficulty, icon: "RecipeSprout")
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func meta(_ title: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(icon).accessibilityHidden(true)
            Text(title)
        }
        .font(RecipeStyle.font(13, relativeTo: .footnote))
        .foregroundStyle(RecipeStyle.muted)
    }

    private var openLabel: some View {
        HStack(spacing: 5) {
            Text("Рецепт")
            Image("RecipeArrow").accessibilityHidden(true)
        }
        .font(RecipeStyle.font(13, relativeTo: .footnote, weight: .semibold))
        .foregroundStyle(RecipeStyle.accentInk)
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .modifier(RecipeOutline(surface: RecipeStyle.control, border: RecipeStyle.accentLine, radius: 20))
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct FavoriteRecipeButton: View {
    @Environment(AppModel.self) private var model
    let recipe: Recipe
    var onCover = true

    var body: some View {
        if onCover {
            button.buttonStyle(.glass).buttonBorderShape(.circle)
        } else {
            button
        }
    }

    private var button: some View {
        Button {
            model.toggleFavorite(recipe)
        } label: {
            Image("NavSaved")
                .resizable()
                .frame(width: 21, height: 21)
                .foregroundStyle(model.isFavorite(recipe) ? Color(red: 0.82, green: 0.30, blue: 0.24) : RecipeStyle.ink)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(model.isFavorite(recipe) ? "Убрать из сохранённого" : "Сохранить рецепт")
    }
}

struct RecipeCover: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(AppModel.self) private var model
    let recipe: Recipe
    var expanded = false
    @State private var illustration: UIImage?

    private var imageName: String {
        let name = recipe.illustrationKey
        return name == "salmon-pasta" ? "SalmonPasta" : name.capitalized
    }

    var body: some View {
        RecipeStyle.gradient(for: recipe)
            .overlay { scheme == .dark ? Color.black.opacity(0.28) : Color.white.opacity(expanded ? 0.20 : 0.28) }
            .overlay {
                Group {
                    if let illustration {
                        Image(uiImage: illustration)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 136, height: 136)
                    } else if recipe.illustrationKey != "plate" {
                        Image(imageName)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .frame(width: expanded ? 120 : 126, height: expanded ? 120 : 126)
                    } else {
                        Image("Plate")
                            .resizable().interpolation(.none).scaledToFit()
                            .frame(width: 58, height: 58)
                    }
                }
                .shadow(color: .black.opacity(0.12), radius: 3, y: 3)
            }
            .frame(height: expanded ? 164 : 170)
            .clipped()
            .accessibilityHidden(true)
            .task(id: recipe.id) {
                illustration = nil
                guard recipe.canLoadIllustration else { return }
                let data = await model.illustration(for: recipe)
                if !Task.isCancelled { illustration = data.flatMap { UIImage(data: $0) } }
            }
    }
}

private struct RecipeEyebrow: View {
    let title: String
    var color = RecipeStyle.muted

    var body: some View {
        Text(title)
            .textCase(.uppercase)
            .tracking(0.55)
            .font(RecipeStyle.font(11, relativeTo: .caption))
            .foregroundStyle(color)
    }
}

private struct RecipeRule: View {
    var body: some View {
        Rectangle().fill(RecipeStyle.line).frame(height: 1)
            .accessibilityHidden(true)
    }
}

struct RecipesView: View {
    @Environment(AppModel.self) private var model
    let title: String
    let recipes: [Recipe]
    let emptyTitle: String
    let emptyCopy: String
    var showsToday = false
    var showsSavedMenus = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                let recommendations = showsToday ? model.recommendations : []
                if !recommendations.isEmpty {
                    RecipeHeading(title: "Для тебя")
                    ForEach(recommendations) { RecipeTile(recipe: $0) }
                }
                RecipeHeading(title: title)
                if showsSavedMenus && !model.savedWeeklyMenus.isEmpty {
                    Text("Меню на неделю")
                        .font(RecipeStyle.font(18, relativeTo: .headline, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    ForEach(model.savedWeeklyMenus) { archived in
                        VStack(alignment: .leading, spacing: 8) {
                            LabeledContent(archived.createdAt.formatted(date: .abbreviated, time: .omitted),
                                           value: money(archived.plan.shopping.total))
                            NavigationLink("Открыть меню", value: Route.weeklyMenu(archived.id))
                                .buttonStyle(StoreButtonStyle())
                            Button("Убрать из сохранённого") { model.removeWeeklyMenu(archived.id) }
                                .buttonStyle(StoreButtonStyle())
                        }
                        .padding(12)
                        .modifier(RecipeOutline())
                    }
                }
                if recipes.isEmpty && (!showsSavedMenus || model.savedWeeklyMenus.isEmpty) {
                    RecipeEmpty(title: emptyTitle, copy: emptyCopy)
                }
                ForEach(recipes.filter { recipe in !recommendations.contains { $0.id == recipe.id } }) { recipe in
                    RecipeTile(recipe: recipe, featured: showsToday && recipe.id == recipes.first?.id)
                }
            }
            .modifier(RecipePageMargins())
        }
        .background(RecipeStyle.paper)
    }
}

struct RecipeHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(RecipeStyle.font(31, relativeTo: .largeTitle, weight: .bold))
            .foregroundStyle(RecipeStyle.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct RecipeEmpty: View {
    let title: String
    let copy: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(RecipeStyle.font(20, relativeTo: .headline, weight: .semibold))
                .foregroundStyle(RecipeStyle.ink)
            Text(copy)
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .modifier(RecipeOutline())
    }
}

struct RecipePageMargins: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                RecipeHeading(title: "История рецептов")
                if !model.historyNote.isEmpty {
                    Text(model.historyNote)
                        .font(RecipeStyle.font(14))
                        .foregroundStyle(RecipeStyle.muted)
                }
                if model.history.isEmpty {
                    RecipeEmpty(title: "История пока пуста", copy: "Здесь появятся рецепты, которые ты соберёшь на главной.")
                }
                ForEach(model.history) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(entry.request.kind.label + " · " + entry.date.formatted(.dateTime.day().month().hour().minute()))
                            .font(RecipeStyle.font(13, relativeTo: .footnote))
                            .foregroundStyle(RecipeStyle.muted)
                        Text(entry.request.text)
                            .font(RecipeStyle.font(23, relativeTo: .title2, weight: .semibold))
                            .foregroundStyle(RecipeStyle.ink)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(entry.recipes) { RecipeTile(recipe: $0) }
                    }
                }
            }
            .modifier(RecipePageMargins())
        }
        .background(RecipeStyle.paper)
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
    var openCart: () -> Void
    var openRecipe: (Recipe) -> Void
    @State private var servings = 2
    @FocusState private var editingRevision: Bool
    @State private var estimate: RecipeCostEstimate?
    @State private var nutrients: RecipeNutrition?

    private var portionRange: ClosedRange<Int> { 1...max(8,recipe.servings) }

    private var request: RecipeRequest? {
        model.history.first { entry in entry.recipes.contains { $0.id == recipe.id } }?.request
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    RecipeCover(recipe: recipe, expanded: true)
                    VStack(alignment: .leading, spacing: 19) {
                        introduction
                        portions
                        if let nutrients { nutritionCard(nutrients) }
                        if let estimate { priceEstimate(estimate) }
                        ingredients
                        if recipe.isGenerated && recipe.hasBrokenInstructions {
                            RecipeHeading(title: "Как приготовить")
                        } else {
                            if let steps = recipe.prepSteps, !steps.isEmpty {
                                instructions("Подготовка продуктов", steps: steps)
                            }
                            instructions("Как приготовить", steps: recipe.steps)
                        }
                        RecipeFeedbackPanel(recipe: recipe, servings: servings, openRecipe: openRecipe, editFocus: $editingRevision)
                        RecipeCartPanel(recipe: recipe, servings: servings, pantry: request?.kind == .pantry ? request?.pantry ?? [] : [],
                                        signIn: connectStore, openCart: openCart, reportCost: { estimate = $0 })
                    }
                    .padding(.horizontal, 19)
                    .padding(.top, 23)
                    .padding(.bottom, 24)
                }
                .modifier(RecipeOutline(radius: 17))
                .padding(.bottom, 20)
                .modifier(RecipePageMargins())
            }
            .revealKeyboardAction(editingRevision ? .revise : nil, using: proxy)
        }
        .background(RecipeStyle.paper)
        .navigationTitle("Рецепт")
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { FavoriteRecipeButton(recipe: recipe, onCover: false) }
        }
        .onAppear { servings = max(1, recipe.servings) }
        .task(id: recipe.id) {
            nutrients = WeeklyEngine.nutrition(recipe)
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 9) {
            RecipeEyebrow(title: recipe.categoryLine + " · " + recipe.difficulty)
            HStack(spacing: 6) {
                Circle().frame(width: 6, height: 6).accessibilityHidden(true)
                Text(recipe.isGenerated ? "Сгенерировано ИИ" : recipe.source == "local" ? "Встроенный рецепт" : "Готовый рецепт приложения")
            }
            .font(RecipeStyle.font(11, relativeTo: .caption, weight: .semibold))
            .foregroundStyle(RecipeStyle.accentInk)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .modifier(RecipeOutline(surface: RecipeStyle.accentSoft, border: RecipeStyle.accentLine, radius: 7))
            if let summary = recipe.vibe?.summary {
                Text("Вайб: " + summary)
                    .font(RecipeStyle.font(12, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
            }
            RecipeHeading(title: recipe.title)
            Text(recipe.description)
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.muted)
                .lineSpacing(4)
            if let request {
                Text("Исходный запрос · " + request.text)
                    .font(RecipeStyle.font(13, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
            }
            if !model.settings.kitchen.allergies.isEmpty {
                Label("Перед готовкой проверь ингредиенты, состав и предупреждения о следах аллергенов на упаковках.",
                      systemImage: "exclamationmark.circle")
                    .font(RecipeStyle.font(13, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
            }
        }
    }

    private var portions: some View {
        VStack(spacing: 5) {
            RecipeRule()
            HStack(spacing: 8) {
                Text("Порции").foregroundStyle(RecipeStyle.muted)
                Spacer()
                portionButton(-1)
                Text(servings.formatted())
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .accessibilityLabel("\(servings) порций")
                portionButton(1)
            }
            .font(RecipeStyle.font(14))
            RecipeRule()
        }
    }

    private func nutritionCard(_ value: RecipeNutrition) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Примерное КБЖУ на порцию").fontWeight(.semibold)
            Text(value.line()).monospacedDigit()
            if let ingredients = value.missingIngredients, !ingredients.isEmpty {
                Text("Пока без расчёта: " + ingredients.joined(separator: ", ") + ".")
                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
            } else {
                Text("Примерно, по весу ингредиентов.")
                    .font(RecipeStyle.font(12)).foregroundStyle(RecipeStyle.muted)
            }
        }
        .font(RecipeStyle.font(14))
        .foregroundStyle(RecipeStyle.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .modifier(RecipeOutline(surface: RecipeStyle.panel, radius: 16))
    }

    private func priceEstimate(_ estimate: RecipeCostEstimate) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Примерная стоимость").fontWeight(.semibold)
                    Spacer(minLength: 12)
                    if let amount = estimate.amount { estimateAmount(amount) }
                }
                VStack(alignment: .leading) {
                    Text("Примерная стоимость").fontWeight(.semibold)
                    if let amount = estimate.amount { estimateAmount(amount) }
                }
            }
            Text(estimate.note).font(RecipeStyle.font(12, relativeTo: .footnote))
        }
        .font(RecipeStyle.font(14))
        .foregroundStyle(RecipeStyle.accentInk)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .modifier(RecipeOutline(surface: RecipeStyle.accentSoft, border: RecipeStyle.accentLine, radius: 16))
        .accessibilityElement(children: .combine)
    }

    private func estimateAmount(_ amount: Double) -> some View {
        Text((amount > 0 ? "≈ " : "") + money(amount)).fontWeight(.bold).monospacedDigit()
    }

    private func portionButton(_ change: Int) -> some View {
        Button {
            servings += change
        } label: {
            Image(systemName: change < 0 ? "minus" : "plus")
                .frame(width: 44, height: 44)
                .background(RecipeStyle.surface, in: .circle)
                .overlay { Circle().strokeBorder(RecipeStyle.line).allowsHitTesting(false) }
        }
        .buttonStyle(.plain)
        .foregroundStyle(RecipeStyle.accentInk)
        .disabled(!portionRange.contains(servings + change))
        .opacity(portionRange.contains(servings + change) ? 1 : 0.4)
        .accessibilityLabel(change < 0 ? "Меньше порций" : "Больше порций")
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("Ингредиенты")
            ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.name)
                    Spacer(minLength: 4)
                    Text(item.measure(scale: Double(servings) / Double(max(1, recipe.servings))))
                        .foregroundStyle(RecipeStyle.muted)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.ink)
                .accessibilityElement(children: .combine)
                RecipeRule()
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(RecipeStyle.font(22, relativeTo: .title2, weight: .semibold))
            .foregroundStyle(RecipeStyle.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func instructions(_ title: String, steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, text in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text((index + 1).formatted() + ".").monospacedDigit()
                    Text(text)
                }
                .font(RecipeStyle.font(14))
                .foregroundStyle(RecipeStyle.ink)
                .lineSpacing(5)
                .accessibilityElement(children: .combine)
            }
        }
    }

}
