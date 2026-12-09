import SwiftUI

struct RecipeRating: Codable {
    let liked: Bool
    let category: String
    let ingredients: Set<String>

    init(_ recipe: Recipe, liked: Bool) {
        self.liked = liked
        category = recipe.categoryName
        ingredients = recipe.ratingIngredients
    }

    func similarity(to recipe: Recipe) -> Int {
        (category == recipe.categoryName ? 3 : 0) + min(3, ingredients.intersection(recipe.ratingIngredients).count)
    }
}

extension Recipe {
    var ratingKey: String { title.trimmed.lowercased().replacingOccurrences(of: "ё", with: "е") }

    var ratingIngredients: Set<String> {
        Set(ingredients.map { ($0.key ?? $0.name).trimmed.lowercased().replacingOccurrences(of: "ё", with: "е") })
    }

    var cookingTips: [String] {
        let allowed = RecipeLanguage.terms([title] + ingredients.map(\.name))
        let provided = (tips ?? []).filter { tip in
            !tip.trimmed.isEmpty && !RecipeLanguage.broken(tip, allowing: allowed) &&
            tip.lowercased().range(of: "(?:отмерь|подготовь) (?:все )?ингредиенты до начала", options: .regularExpression) == nil
        }
        if !provided.isEmpty { return provided }
        let food = ([title] + ingredients.map(\.name)).joined(separator: " ").lowercased()
        let instructions = ((prepSteps ?? []) + steps).joined(separator: " ").lowercased()
        return Array(Self.techniqueTips.filter { ingredient, method, _ in
            food.range(of: ingredient, options: .regularExpression) != nil &&
            instructions.range(of: method, options: .regularExpression) != nil
        }.prefix(2).map(\.2))
    }

    private static let techniqueTips: [(String, String, String)] = [
        ("омлет|яичниц", "сковород|обжар|жар", "Убавь нагрев после того, как края схватятся: середина успеет приготовиться, а низ не подгорит."),
        ("олад|панкейк|блин", "сковород|обжар|жар", "Проверь нагрев на первой небольшой порции теста. Если она темнеет раньше, чем схватываются края, убавь огонь."),
        ("кесадил|тортиль", "сковород|обжар|жар", "Выкладывай начинку тонким слоем и оставь край свободным, чтобы лепёшку можно было перевернуть."),
        ("паст[ауые]|спагетти|макарон|феттуч|пенне|лингвин", "соус|смешай|перемешай", "Добавляй воду от варки пасты по ложке, если соус нужно сделать текучим. Так он будет лучше держаться на пасте."),
        ("гриб|шампиньон", "сковород|обжар|жар", "Жарь грибы в один слой или партиями. Так они подрумянятся и не будут тушиться в собственном соку."),
        ("лосос|форел|рыб[ауы]|треск|дорад", "сковород|обжар|жар", "Обсуши поверхность рыбы перед сковородой и дай корочке схватиться, прежде чем переворачивать."),
        ("салат", "заправ|перемешай|смешай", "Если готовишь салат заранее, держи заправку отдельно. Добавь её при подаче, чтобы овощи сохранили хруст."),
        ("суп|рамен|борщ|бульон", "вари|варит|кипен|кипят|туш", "После закипания убавь нагрев до мелких пузырьков. Так жидкость не выкипит слишком быстро, а овощи сохранят форму."),
        ("гречк|рис|булгур|кускус", "вари|варит|кипен|кипят", "Дай крупе постоять под крышкой после выключения огня и разрыхли её вилкой перед подачей."),
        ("карри|рагу|тушен", "туш|томи", "Проверь густоту соуса в конце. Если он жидкий, дай ему немного выпариться без крышки."),
        ("картоф|морков|кабач|овощ", "духовк|запек", "Нарежь овощи кусочками похожего размера и разложи в один слой, чтобы они запекались равномерно."),
        ("торт|кекс|пирог|печенье|запекан", "духовк|выпек", "Заранее разогрей духовку. Перед тем как доставать форму, проверь готовность в центре, где тесто прогревается медленнее."),
    ]

}

struct RecipeFeedbackPanel: View {
    @Environment(AppModel.self) private var model
    let recipe: Recipe
    let servings: Int
    let openRecipe: (Recipe) -> Void
    let editFocus: FocusState<Bool>.Binding
    @State private var change = ""
    @State private var status = ""
    @State private var working = false
    private let changeLimit = 68
    private let presets = [
        ("Быстрее", "Упрости приготовление, чтобы оно заняло меньше времени."),
        ("Подешевле", "Подбери более доступные ингредиенты."),
        ("Меньше посуды", "Адаптируй рецепт для одной кастрюли или сковороды.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            let tips = recipe.cookingTips
            if recipe.isGenerated && recipe.hasBrokenInstructions {
                VStack(alignment: .leading, spacing: 8) {
                    Text("В шагах этого рецепта есть ошибки.").foregroundStyle(RecipeStyle.muted)
                    Button(working ? "Переписываю…" : "Переписать шаги") {
                        Task { await revise("Перепиши шаги целиком на грамотном русском. Сохрани ингредиенты.") }
                    }
                    .buttonStyle(StoreButtonStyle(prominent: true))
                    .disabled(model.isGenerating || working)
                    if !status.isEmpty { Text(status).foregroundStyle(RecipeStyle.error) }
                }
            } else if !tips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Чтобы получилось", systemImage: "lightbulb")
                        .font(RecipeStyle.font(16, relativeTo: .headline, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(tips.enumerated()), id: \.offset) { _, tip in
                        Text(tip).font(RecipeStyle.font(14, relativeTo: .subheadline))
                    }
                }
                .foregroundStyle(RecipeStyle.accentInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .modifier(RecipeOutline(surface: RecipeStyle.accentSoft, border: RecipeStyle.accentLine))
            }

            DisclosureGroup("Доработать рецепт") {
                VStack(alignment: .leading, spacing: 10) {
                    Menu("Варианты изменений", systemImage: "sparkles") {
                        ForEach(presets, id: \.0) { preset in
                            Button(preset.0) { change = preset.1 }
                        }
                    }
                    TextField("Что изменить?", text: $change, axis: .vertical)
                        .focused(editFocus)
                        .lineLimit(2...4)
                        .padding(10)
                        .modifier(RecipeOutline())
                    Button {
                        editFocus.wrappedValue = false
                        Task { await revise() }
                    } label: {
                        if working { ProgressView().accessibilityLabel("Готовлю новый вариант") }
                        else { Text("Собрать новый вариант") }
                    }
                    .buttonStyle(StoreButtonStyle(prominent: true))
                    .padding(.bottom, 6)
                    .id(KeyboardAction.revise)
                    .disabled(model.isGenerating || change.trimmed.isEmpty || change.trimmed.utf16.count > changeLimit)
                    if !status.isEmpty { Text(status).foregroundStyle(RecipeStyle.error) }
                    if change.trimmed.utf16.count > changeLimit {
                        Text("Сократи пожелание до \(changeLimit) символов.").foregroundStyle(RecipeStyle.error)
                    }
                }
                .padding(.top, 8)
            }
            .font(RecipeStyle.font(14, relativeTo: .subheadline, weight: .medium))
            .tint(RecipeStyle.accentInk)
            .padding(14)
            .modifier(RecipeOutline(surface: RecipeStyle.panel))

            VStack(alignment: .leading, spacing: 8) {
                Text("Как тебе рецепт?")
                    .font(RecipeStyle.font(16, relativeTo: .headline, weight: .semibold))
                ViewThatFits(in: .horizontal) {
                    HStack { ratingButton(true); ratingButton(false) }
                    VStack(alignment: .leading) { ratingButton(true); ratingButton(false) }
                }
                if let liked = model.ratings[recipe.ratingKey]?.liked {
                    Label(liked ? "Оценка сохранена · Нравится" : "Оценка сохранена · Не моё", systemImage: "checkmark.circle")
                        .font(RecipeStyle.font(13, relativeTo: .footnote))
                        .foregroundStyle(RecipeStyle.accentInk)
                }
            }
        }
    }

    private func ratingButton(_ liked: Bool) -> some View {
        let selected = model.ratings[recipe.ratingKey]?.liked == liked
        return Button {
            model.rate(recipe, liked: liked)
        } label: {
            Label(liked ? "Нравится" : "Не моё", systemImage: (liked ? "hand.thumbsup" : "hand.thumbsdown") + (selected ? ".fill" : ""))
        }
        .buttonStyle(StoreButtonStyle(selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func revise(_ instruction: String? = nil) async {
        working = true
        status = ""
        defer { working = false }
        do {
            if let result = try await model.revise(recipe, change: instruction ?? change.trimmed, servings: servings) {
                change = ""
                openRecipe(result)
            } else if !Task.isCancelled {
                status = "Вариант не нашёлся. Попробуй сформулировать пожелание иначе."
            }
        } catch {
            if !Task.isCancelled { status = error.localizedDescription }
        }
    }
}
