import SwiftUI

@main
struct SouPastaApp: App {
    @State private var model = AppModel()
    @AppStorage("soupasta-theme") private var theme = AppTheme.system
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(theme.colorScheme)
                .task { await model.restore() }
                .onChange(of: phase) { _, phase in
                    if phase == .active { Task { await model.syncHistory() } }
                }
        }
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: Self { self }

    var label: String {
        switch self {
        case .system: "Как в системе"
        case .light: "Светлая"
        case .dark: "Тёмная"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum Route: Hashable {
    case history
    case recipe(Recipe)
}

struct RootView: View {
    private enum Section: Hashable { case home, recipes, cart, saved }
    @Environment(AppModel.self) private var model
    @State private var selection = Section.home
    @State private var home: [Route] = []
    @State private var recipes: [Route] = []
    @State private var cart: [Route] = []
    @State private var saved: [Route] = []
    @State private var profile = false
    @State private var storeLogin = false

    var body: some View {
        TabView(selection: $selection) {
            Tab("Главная", systemImage: "house.fill", value: .home) {
                stack($home) { HomeView { home.append(.recipe($0)) } }
            }
            Tab("Рецепты", systemImage: "book", value: .recipes) {
                stack($recipes) {
                    RecipesView(title: "Рецепты", recipes: model.settings.kitchen.allergies.isEmpty ? Recipe.ideas : [],
                                emptyTitle: "Подбери рецепт под себя",
                                emptyCopy: "Твои аллергии будут учтены при генерации с главной.")
                }
            }
            Tab("Корзина", systemImage: "cart", value: .cart) {
                stack($cart) { CartView { storeLogin = true } }
                    .badge(model.cart?.items.count ?? 0)
            }
            Tab("Сохранённое", systemImage: "heart", value: .saved) {
                stack($saved) {
                    RecipesView(title: "Сохранённое", recipes: model.favorites, emptyTitle: "Пока пусто",
                                emptyCopy: "Нажми сердечко в рецепте, чтобы сохранить его здесь.")
                }
            }
        }
        .tint(.accentColor)
        .sheet(isPresented: $profile) {
            ProfileView()
        }
        .sheet(isPresented: $storeLogin) {
            NavigationStack { StoreSignInView(presentedAsSheet: true) }
        }
    }

    private func stack<Content: View>(_ path: Binding<[Route]>, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: path) {
            content()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Аккаунт", systemImage: "person.crop.circle") { profile = true }
                            .labelStyle(.iconOnly)
                    }
                    ToolbarItem(placement: .principal) {
                        Image("Brand").resizable().scaledToFit()
                            .frame(width: 144, height: 38)
                            .accessibilityLabel("SouPasta")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("История", systemImage: "clock.arrow.circlepath") {
                            path.wrappedValue.append(.history)
                        }
                        .labelStyle(.iconOnly)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .history: HistoryView()
                    case .recipe(let recipe): RecipeView(recipe: recipe) { storeLogin = true }
                    }
                }
        }
    }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var editing: Bool
    @State private var mode: RecipeRequest.Kind = .dish
    @State private var dish = ""
    @State private var pantry = ""
    @State private var results: [Recipe] = []
    @State private var feedback = ""
    @State private var vibe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var openRecipe: (Recipe) -> Void

    private var input: Binding<String> { mode == .dish ? $dish : $pantry }
    private var placeholder: String { mode == .dish ? "Например, паста с лососем" : "Например, яйца, помидоры, сыр" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                hero
                Picker("Как подобрать рецепт", selection: $mode) {
                    ForEach(RecipeRequest.Kind.allCases) { value in Text(value.label).tag(value) }
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { _, _ in
                    results = []
                    feedback = ""
                }
                composer
                if model.isGenerating { loading }
                if !feedback.isEmpty {
                    Label(feedback, systemImage: "info.circle")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if !results.isEmpty {
                    Section {
                        ForEach(results) { recipe in
                            NavigationLink(value: Route.recipe(recipe)) { RecipeTile(recipe: recipe) }
                                .buttonStyle(.plain)
                        }
                    } header: {
                        Text("Что можно приготовить").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $vibe) { VibeView() }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { editing = false }
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 8) {
            Image("Lemon")
                .resizable().scaledToFit().frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text("Что приготовить \(Text("сегодня?").italic().fontDesign(.serif).foregroundStyle(Color.accentColor))")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("Напиши, чего хочется, или расскажи, что есть дома.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(placeholder, text: input, axis: .vertical)
                .lineLimit(3...6)
                .focused($editing)
                .accessibilityLabel(mode == .dish ? "Название блюда" : "Продукты дома")
            ViewThatFits(in: .horizontal) {
                HStack { vibeButton; Spacer(); generateButton }
                VStack(alignment: .leading, spacing: 12) { vibeButton; generateButton }
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 24))
    }

    private var vibeButton: some View {
        Button("Вайб", systemImage: "slider.horizontal.3") { vibe = true }
            .buttonStyle(.glass)
            .controlSize(.large)
            .accessibilityHint("Бюджет, время, порции и ограничения")
    }

    private var generateButton: some View {
        Button(mode == .dish ? "Собрать рецепт" : "Подобрать блюда", systemImage: "sparkle") {
            editing = false
            Task { await generate() }
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(model.isGenerating || input.wrappedValue.trimmed.isEmpty)
    }

    private var loading: some View {
        HStack {
            ProgressView()
            Image(systemName: "fork.knife")
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                .accessibilityHidden(true)
            Text("Готовлю рецепт…").font(.subheadline)
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }

    private func generate() async {
        let selection = mode
        let text = input.wrappedValue.trimmed
        let list = selection == .dish ? [] : text.ingredientList
        if (selection == .dish && text.count > 100) || list.count > 20 || list.contains(where: { $0.count > 80 }) {
            feedback = selection == .dish ? "Введи название до 100 символов." : "Можно добавить до 20 продуктов, до 80 символов на название."
            return
        }
        feedback = ""
        results = []
        do {
            let recipes = try await model.generate(RecipeRequest(kind: selection, text: text, pantry: list))
            guard mode == selection else { return }
            results = recipes
            if recipes.isEmpty {
                feedback = "Подходящие блюда не нашлись. Попробуй добавить продукты или изменить запрос."
            } else if selection == .dish, let first = recipes.first {
                openRecipe(first)
            }
        } catch {
            if mode == selection { feedback = error.localizedDescription }
        }
    }
}

struct VibeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var settings = RecipeSettings()

    var body: some View {
        NavigationStack {
            Form {
                Section("Бюджет и усилия") {
                    Picker("Бюджет", selection: $settings.recipeVibe.budget) {
                        ForEach(RecipeSettings.Vibe.Budget.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Сколько усилий", selection: $settings.recipeVibe.effort) {
                        ForEach(RecipeSettings.Vibe.Effort.allCases) { Text($0.label).tag($0) }
                    }
                }
                Section("Время и порции") {
                    Picker("Время", selection: $settings.maxTime) {
                        Text("Любое").tag(nil as Int?)
                        ForEach([15, 30, 45], id: \.self) { Text("До \($0) мин").tag(Optional($0)) }
                    }
                    Stepper("Порций: \(settings.servings)", value: $settings.servings, in: 1...4)
                }
                Section("Ограничения") {
                    Toggle("Без мяса", isOn: diet("vegetarian"))
                    Toggle("Без молочного", isOn: diet("dairyFree"))
                    Toggle("Без глютена", isOn: diet("glutenFree"))
                }
            }
            .navigationTitle("Вайб рецепта")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        settings.kitchen = model.settings.kitchen
                        model.saveSettings(settings)
                        dismiss()
                    }
                }
            }
        }
        .onAppear { settings = model.settings }
    }

    private func diet(_ name: String) -> Binding<Bool> {
        Binding(get: { settings.diets.contains(name) }, set: { enabled in
            settings.diets.removeAll { $0 == name }
            if enabled { settings.diets.append(name) }
        })
    }
}
