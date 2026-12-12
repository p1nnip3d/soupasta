import SwiftUI
import UserNotifications

@main
struct SouPastaApp: App {
    @State private var model = AppModel()
    @State private var timers = KitchenTimers()
    @AppStorage("soupasta-theme") private var theme = AppTheme.system
    @Environment(\.scenePhase) private var phase

    init() {
        UNUserNotificationCenter.current().delegate = TimerNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(timers)
                .preferredColorScheme(theme.colorScheme)
                .sensoryFeedback(.success, trigger: model.generationCompletionCount) { _, _ in
                    phase == .active
                }
                .task { WatchSync.shared.activate(timers: timers) }
                .task { await model.restore() }
                .onChange(of: phase) { _, phase in
                    if phase == .active {
                        model.wakeServer()
                        Task { await model.syncHistory() }
                    }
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
    case weeklyMenu(UUID)
    case history
    case recipe(Recipe, focus: CartShoppingFocus? = nil)
}

struct RootView: View {
    private enum Section: CaseIterable {
        case home, recipes, week, cart, saved

        var title: String {
            switch self {
            case .home: "Главная"
            case .recipes: "Рецепты"
            case .week: "Меню"
            case .cart: "Корзина"
            case .saved: "Сохранённое"
            }
        }

        var icon: NavigationPixel.Symbol {
            switch self {
            case .home: .home
            case .recipes: .recipes
            case .week: .week
            case .cart: .cart
            case .saved: .saved
            }
        }
    }
    private static let homeIllustrations = ["Lemon", "Omelet", "Pasta", "Curry", "Buckwheat", "Soup",
                                            "Quesadilla", "Salmon", "Chicken", "Pancakes", "Rice",
                                            "Salad", "Cake", "Sandwich", "Dinner", "Ramen", "SalmonPasta"]
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var keyboardVisible = false
    @State private var dockWidth: CGFloat = 0
    @State private var dockHeight: CGFloat = 64
    @GestureState private var dockDrag: CGFloat?
    @State private var selection = Section.home
    @State private var home: [Route] = []
    @State private var recipes: [Route] = []
    @State private var week: [Route] = []
    @State private var cart: [Route] = []
    @State private var saved: [Route] = []
    @State private var profile = false
    @State private var storeLogin = false
    @State private var homeIllustration = homeIllustrations.randomElement() ?? "Lemon"

    var body: some View {
        GeometryReader { geometry in
            let dockDrop = min(16, max(0, geometry.safeAreaInsets.bottom - 16))
            tabs.safeAreaInset(edge: .bottom, spacing: keyboardVisible ? 0 : -dockDrop) {
                if !keyboardVisible { dock.offset(y: dockDrop) }
            }
        }
        .background { RecipeStyle.paper.ignoresSafeArea() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
        .tint(RecipeStyle.accent)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onChange(of: selection) { previous, next in
            if previous != .home, next == .home {
                homeIllustration = Self.homeIllustrations.filter { $0 != homeIllustration }.randomElement() ?? "Lemon"
            }
        }
        .sheet(isPresented: $profile) {
            ProfileView()
        }
        .sheet(isPresented: $storeLogin) {
            NavigationStack { StoreSignInView(presentedAsSheet: true) }
        }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            Tab("Главная", image: "NavHome", value: .home) {
                stack($home) {
                    HomeView(illustration: homeIllustration,
                             isCurrent: selection == .home && home.isEmpty && !profile && !storeLogin,
                             dockClearance: keyboardVisible ? 0 : dockHeight) { home.append(.recipe($0)) }
                }
            }
            Tab("Рецепты", image: "NavRecipes", value: .recipes) {
                stack($recipes) {
                    RecipesView(title: "Вкусные идеи", recipes: model.readyRecipes,
                                emptyTitle: "Подбери рецепт под себя",
                                emptyCopy: "Твои аллергии будут учтены при генерации с главной.",
                                showsToday: true)
                }
            }
            Tab("Меню", systemImage: "calendar", value: .week) {
                stack($week) {
                    WeeklyMenuView(openRecipe: { week.append(.recipe($0)) }, signIn: { storeLogin = true },
                                   openCart: showCart, dockClearance: keyboardVisible ? 0 : dockHeight, showSaved: showSavedMenus)
                }
            }
            Tab("Корзина", image: "NavCart", value: .cart) {
                stack($cart) {
                    CartView(signIn: { storeLogin = true }, browse: { selection = .recipes },
                             openRecipe: { cart.append(.recipe($0, focus: $1)) })
                }
            }
            Tab("Сохранённое", image: "NavSaved", value: .saved) {
                stack($saved) {
                    RecipesView(title: "Сохранённое", recipes: model.favorites,
                                emptyTitle: "Здесь появятся любимые рецепты",
                                emptyCopy: "Сохрани любимый рецепт или готовое меню на неделю.", showsSavedMenus: true)
                }
            }
        }
    }

    private func showSavedMenus() {
        saved.removeAll()
        selection = .saved
    }

    private func showCart() {
        cart.removeAll()
        selection = .cart
    }

    private var dock: some View {
        HStack(spacing: dockSpacing) {
            ForEach(Section.allCases, id: \.self) { section in
                dockButton(section)
            }
        }
        .contentShape(.rect)
        .simultaneousGesture(dockDragGesture)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { dockWidth = $0 }
        .background {
            GlassEffectContainer {
                GeometryReader { geometry in
                    let width = dockSlotWidth(in: geometry.size.width)
                    let offset = dockOffset(slotWidth: width, translation: dockDrag ?? 0)
                    Color.clear
                        .frame(width: width, height: geometry.size.height)
                        .glassEffect(.regular.tint(RecipeStyle.accentSoft.opacity(0.8)).interactive(),
                                     in: .rect(cornerRadius: 20))
                        .scaleEffect(x: dockDrag != nil && !reduceMotion ? 1.08 : 1,
                                     y: dockDrag != nil && !reduceMotion ? 1.12 : 1)
                        .offset(x: offset)
                        .animation(dockDrag == nil ? dockAnimation : nil, value: offset)
                        .animation(dockAnimation, value: dockDrag != nil)
                }
            }
            .allowsHitTesting(false)
        }
        .padding(5)
        .glassEffect(.regular, in: .rect(cornerRadius: 27))
        .frame(maxWidth: 490)
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { dockHeight = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Вкладки")
    }

    private let dockSpacing: CGFloat = 4

    private var dockAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.79)
    }

    private func dockSlotWidth(in width: CGFloat) -> CGFloat {
        let count = CGFloat(Section.allCases.count)
        return max(0, (width - dockSpacing * (count - 1)) / count)
    }

    private func dockOffset(slotWidth: CGFloat, translation: CGFloat) -> CGFloat {
        let stride = slotWidth + dockSpacing
        let index = Section.allCases.firstIndex(of: selection) ?? 0
        return min(CGFloat(Section.allCases.count - 1) * stride, max(0, CGFloat(index) * stride + translation))
    }

    private func dockSection(slotWidth: CGFloat, translation: CGFloat) -> Section {
        let index = Int((dockOffset(slotWidth: slotWidth, translation: translation) / (slotWidth + dockSpacing)).rounded())
        return Section.allCases[index]
    }

    private func startsOnDockSelection(_ gesture: DragGesture.Value) -> Bool {
        let width = dockSlotWidth(in: dockWidth)
        guard width > 0, abs(gesture.translation.width) > abs(gesture.translation.height) else { return false }
        let start = dockOffset(slotWidth: width, translation: 0)
        return (start...(start + width)).contains(gesture.startLocation.x)
    }

    private var dockDragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($dockDrag) { gesture, drag, transaction in
                guard drag != nil || startsOnDockSelection(gesture) else { return }
                transaction.animation = nil
                drag = gesture.translation.width
            }
            .onEnded { gesture in
                guard dockDrag != nil || startsOnDockSelection(gesture) else { return }
                let section = dockSection(slotWidth: dockSlotWidth(in: dockWidth), translation: gesture.translation.width)
                withAnimation(dockAnimation) { selection = section }
            }
    }

    private func dockButton(_ section: Section) -> some View {
        let active = selection == section
        let highlighted = dockDrag.map { dockSection(slotWidth: dockSlotWidth(in: dockWidth), translation: $0) == section } ?? active
        return Button {
            guard dockDrag == nil else { return }
            withAnimation(dockAnimation) {
                if active { returnToSection(section) }
                else { selection = section }
            }
        } label: {
            VStack(spacing: 3) {
                NavigationPixel(symbol: section.icon, selected: highlighted, size: 23)
                    .overlay(alignment: .topTrailing) {
                        if section == .cart, let count = model.cart?.items.count, count > 0 {
                            Text(count.formatted())
                                .font(.caption2.bold())
                                .foregroundStyle(RecipeStyle.surface)
                                .padding(.horizontal, 4).padding(.vertical, 2)
                                .background(RecipeStyle.accent, in: .capsule)
                                .offset(x: 10, y: -6)
                                .accessibilityHidden(true)
                        }
                    }
                Text(section.title)
                    .font(RecipeStyle.font(11, relativeTo: .caption2, weight: highlighted ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(highlighted ? RecipeStyle.accentInk : RecipeStyle.navigationInk)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(DockPressStyle())
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityValue(section == .cart ? (model.cart?.items.count ?? 0).formatted() + " поз." : "")
    }

    private func returnToSection(_ section: Section) {
        let path: Binding<[Route]>
        switch section {
        case .home: path = $home
        case .recipes: path = $recipes
        case .week: path = $week
        case .cart: path = $cart
        case .saved: path = $saved
        }
        if case .recipe? = path.wrappedValue.last {
            while case .recipe? = path.wrappedValue.last { path.wrappedValue.removeLast() }
        } else { path.wrappedValue.removeAll() }
    }

    private func stack<Content: View>(_ path: Binding<[Route]>, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: path) {
            content()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            profile = true
                        } label: {
                            NavigationPixel(symbol: .account, size: 22)
                        }
                        .accessibilityLabel("Аккаунт")
                    }
                    ToolbarItem(placement: .principal) {
                        Image("Brand").resizable().scaledToFit()
                            .frame(width: 144, height: 38)
                            .accessibilityLabel("SouPasta")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            path.wrappedValue.append(.history)
                        } label: {
                            NavigationPixel(symbol: .history, size: 22)
                        }
                        .accessibilityLabel("История")
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .history: HistoryView()
                    case .weeklyMenu(let id):
                        if let archived = model.savedWeeklyMenus.first(where: { $0.id == id }) {
                            WeeklyMenuView(openRecipe: { path.wrappedValue.append(.recipe($0)) },
                                           signIn: { storeLogin = true }, openCart: showCart,
                                           dockClearance: keyboardVisible ? 0 : dockHeight, savedMenu: archived)
                                .navigationTitle("Сохранённое меню")
                                .navigationBarTitleDisplayMode(.inline)
                        }
                    case .recipe(let recipe, let focus):
                        RecipeView(recipe: recipe, focus: focus, connectStore: { storeLogin = true }, openCart: showCart,
                                   openRecipe: { path.wrappedValue.append(.recipe($0)) },
                                   dockClearance: keyboardVisible ? 0 : dockHeight)
                    }
                }
        }
        .toolbarVisibility(.hidden, for: .tabBar)
    }
}

private struct DockPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

enum HomeInput: Hashable { case prompt, mood, answer }
enum KeyboardAction: Hashable { case prompt, mood, revise }

extension View {
    func revealKeyboardAction(_ target: KeyboardAction?, using proxy: ScrollViewProxy) -> some View {
        onChange(of: target) { _, action in
            guard let action else { return }
            withAnimation(.easeOut(duration: 0.22)) { proxy.scrollTo(action, anchor: .bottom) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            guard let target else { return }
            withAnimation(.easeOut(duration: 0.22)) { proxy.scrollTo(target, anchor: .bottom) }
        }
    }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focusedField: HomeInput?
    @State private var promptVisible = false
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var modeIndicator
    @ScaledMetric(relativeTo: .subheadline) private var suggestionHeight = 46.0
    @State private var mode: RecipeRequest.Kind = .dish
    @State private var dish = ""
    @State private var pantry = ""
    @State private var results: [Recipe] = []
    @State private var feedback = ""
    @State private var vibe = false
    @State private var kitchen = false
    @State private var lastSurprise: String?
    @State private var moodOpen = false
    @State private var addingOwnRecipe = false
    @State private var moodWorking = false
    @State private var submitting = false
    @State private var typedExample: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let illustration: String
    let isCurrent: Bool
    let dockClearance: CGFloat
    var openRecipe: (Recipe) -> Void

    private var input: Binding<String> { mode == .dish ? $dish : $pantry }
    private var promptExamples: [String] {
        mode == .dish ? ["паста с лососем", "грибной суп", "банановые оладьи", "карри с нутом"]
                      : ["яйца, помидоры, сыр", "нут, морковь, рис", "банан, овсянка, молоко"]
    }
    private var animateExample: Bool { focusedField == nil && !cooking && !reduceMotion && input.wrappedValue.isEmpty }
    private var placeholder: String {
        "Например, " + (animateExample ? typedExample ?? promptExamples[0] : promptExamples[0])
    }

    private func typeExamples() async {
        typedExample = nil
        guard animateExample else { return }
        let examples = promptExamples
        let haptic = UISelectionFeedbackGenerator()
        do {
            while !Task.isCancelled {
                for example in examples {
                    try Task.checkCancellation()
                    typedExample = ""
                    for letter in example {
                        try await Task.sleep(for: .milliseconds(65))
                        typedExample?.append(letter)
                        if isCurrent && promptVisible && !kitchen && scenePhase == .active {
                            haptic.selectionChanged()
                            haptic.prepare()
                        }
                    }
                    try await Task.sleep(for: .milliseconds(1900))
                }
            }
        } catch is CancellationError {
            // The user can edit immediately or switch modes while the hint is animating.
        } catch { }
    }
    private var cooking: Bool { submitting || moodWorking || model.isGenerating }
    private var modeAnimation: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.24) }

    var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        hero
                        modeSelector
                        modeHint
                        composer
                        VStack(spacing: 8) {
                            moodActions
                            if moodOpen {
                                MoodRecipePanel(working: $moodWorking, focus: $focusedField) { recipe in
                                    withAnimation(modeAnimation) { moodOpen = false }
                                    openRecipe(recipe)
                                }
                                .transition(.opacity.combined(with: .offset(y: -6)))
                            }
                        }
                        if mode == .pantry {
                            pantrySuggestions.transition(.opacity)
                        }
                        if !feedback.isEmpty {
                            Label(feedback, systemImage: "info.circle")
                                .font(RecipeStyle.font(14, relativeTo: .subheadline)).foregroundStyle(RecipeStyle.muted)
                        }
                        if !results.isEmpty {
                            Section {
                                ForEach(results) { recipe in
                                    RecipeTile(recipe: recipe)
                                }
                            } header: {
                                Text("Что можно приготовить")
                                    .font(RecipeStyle.font(23, relativeTo: .title2, weight: .semibold))
                                    .foregroundStyle(RecipeStyle.ink)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, max(22, dockClearance + 12))
                    .frame(maxWidth: 560)
                    // Centred when everything fits; scrolls only when an open panel needs more room.
                    .frame(maxWidth: .infinity, minHeight: viewport.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .revealKeyboardAction(focusedField.map { $0 == .prompt ? .prompt : .mood }, using: proxy)
            }
        }
        .background(RecipeStyle.paper.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $kitchen) {
            NavigationStack {
                KitchenView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Готово") { kitchen = false }
                        }
                    }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focusedField != nil {
                Button("Готово") { focusedField = nil }
                    .buttonStyle(.glass)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 8) {
            ZStack {
                if cooking {
                    RecipeCookingView().transition(.opacity)
                } else if reduceMotion {
                    heroImage
                } else {
                    heroImage.phaseAnimator([false, true]) { content, raised in
                        content.offset(y: raised ? -4 : 2)
                    } animation: { _ in .easeInOut(duration: 2.4) }
                }
            }
            .frame(width: 82, height: 82)
            .animation(modeAnimation, value: cooking)
            .accessibilityHidden(true)
            let today = Text("сегодня?")
                .font(.system(.largeTitle, design: .serif).italic())
                .foregroundStyle(RecipeStyle.accent)
            Text("Что приготовить \(today)")
                .font(RecipeStyle.font(35, relativeTo: .largeTitle, weight: .bold))
                .foregroundStyle(RecipeStyle.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
    }

    private var heroImage: some View {
        Image(illustration)
            .resizable().interpolation(.none).scaledToFit()
            .transition(.opacity)
    }

    private var modeSelector: some View {
        HStack(spacing: 4) {
            ForEach(RecipeRequest.Kind.allCases) { value in
                Button {
                    switchMode(to: value)
                } label: {
                    Text(value.label)
                        .font(RecipeStyle.font(13, relativeTo: .subheadline, weight: .semibold))
                        .foregroundStyle(mode == value ? RecipeStyle.accentInk : RecipeStyle.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 38)
                        .background {
                            if mode == value {
                                Capsule()
                                    .fill(RecipeStyle.accentSoft)
                                    .matchedGeometryEffect(id: "selectedMode", in: modeIndicator)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == value ? .isSelected : [])
            }
        }
        .padding(4)
        .modifier(RecipeOutline(surface: RecipeStyle.modeTrack, radius: 24))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Как подобрать рецепт")
        .sensoryFeedback(.selection, trigger: mode)
    }

    private func switchMode(to value: RecipeRequest.Kind) {
        guard mode != value else { return }
        withAnimation(modeAnimation) {
            mode = value
            results = []
            feedback = ""
        }
    }

    private var modeHint: some View {
        ZStack {
            modeHint("Напиши, что хочется приготовить", for: .dish)
            modeHint("Перечисли продукты через запятую", for: .pantry)
        }
        .font(RecipeStyle.font(14, relativeTo: .subheadline))
        .foregroundStyle(RecipeStyle.muted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func modeHint(_ title: String, for selection: RecipeRequest.Kind) -> some View {
        Text(title)
            .opacity(mode == selection ? 1 : 0)
            .accessibilityHidden(mode != selection)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("", text: input, prompt: Text(placeholder).foregroundStyle(RecipeStyle.muted), axis: .vertical)
                .font(RecipeStyle.font(16))
                .foregroundStyle(RecipeStyle.ink)
                .lineLimit(1...4)
                .focused($focusedField, equals: .prompt)
                .accessibilityLabel(mode == .dish ? "Название блюда" : "Продукты дома")
                .padding(.horizontal, 18)
                .padding(.vertical, 15)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                .modifier(RecipeOutline(border: focusedField == .prompt ? RecipeStyle.accentLine : RecipeStyle.purchaseLine, radius: 24))
                .onScrollVisibilityChange(threshold: 0.9) { promptVisible = $0 }
                .task(id: animateExample && isCurrent && promptVisible && !kitchen && scenePhase == .active
                      ? mode.rawValue : nil as String?) {
                    guard isCurrent && promptVisible && !kitchen && scenePhase == .active else {
                        typedExample = nil
                        return
                    }
                    await typeExamples()
                }
            generateButton
                .id(KeyboardAction.prompt)
            vibeButton
            if vibe {
                RecipeVibePanel(onClose: toggleVibe, onKitchen: { kitchen = true })
                    .transition(.opacity)
            }
        }
    }

    private var pantrySuggestions: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(["яйца", "помидоры", "картофель", "курица"], id: \.self) { item in
                    let selected = pantry.ingredientList.contains(item)
                    Button(item) {
                        var items = pantry.ingredientList
                        if selected { items.removeAll { $0 == item } }
                        else { items.append(item) }
                        pantry = items.joined(separator: ", ")
                    }
                    .buttonStyle(StoreButtonStyle(selected: selected))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(height: suggestionHeight)
        .accessibilityLabel("Добавить продукты")
    }

    private var moodActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { moodButton; surpriseButton; ownRecipeButton }
            VStack(spacing: 2) {
                HStack(spacing: 4) { moodButton; surpriseButton }
                ownRecipeButton
            }
            VStack(spacing: 2) { moodButton; surpriseButton; ownRecipeButton }
        }
        .frame(maxWidth: .infinity)
        .disabled(cooking)
        .sheet(isPresented: $addingOwnRecipe) {
            OwnRecipeSheet { recipe in openRecipe(recipe) }
        }
    }

    private var moodButton: some View {
        Button {
            focusedField = nil
            withAnimation(modeAnimation) {
                moodOpen.toggle()
                if moodOpen { vibe = false }
            }
        } label: {
            Label("По настроению", systemImage: "sparkles")
        }
        .buttonStyle(QuietButtonStyle(selected: moodOpen))
        .accessibilityAddTraits(moodOpen ? .isSelected : [])
    }

    private var surpriseButton: some View {
        Button {
            suggest()
        } label: {
            Label("Удиви меня", systemImage: "shuffle")
        }
        .buttonStyle(QuietButtonStyle())
    }

    private var ownRecipeButton: some View {
        Button {
            focusedField = nil
            addingOwnRecipe = true
        } label: {
            Label("Свой рецепт", systemImage: "plus")
        }
        .buttonStyle(QuietButtonStyle())
    }

    private func suggest() {
        let unratedOrLiked = model.readyRecipes.filter { model.ratings[$0.ratingKey]?.liked != false }
        let alternatives = unratedOrLiked.filter { $0.id != lastSurprise }
        guard let recipe = (alternatives.isEmpty ? unratedOrLiked : alternatives).randomElement() else {
            feedback = "Готовый рецепт с этими настройками не нашёлся. Можно собрать свой выше."
            return
        }
        focusedField = nil
        feedback = ""
        lastSurprise = recipe.id
        moodOpen = false
        openRecipe(recipe)
    }

    private var vibeSummary: String {
        let settings = model.settings
        var parts = [settings.maxTime.map { "до \($0) мин" } ?? "любое время", servingsLabel(settings.servings)]
        let dietLabels = ["vegetarian": "без мяса", "dairyFree": "без молочного", "glutenFree": "без глютена"]
        parts += settings.diets.compactMap { dietLabels[$0] }
        if settings.recipeVibe.budget != .balanced { parts.append(settings.recipeVibe.budget.label.lowercased()) }
        if settings.recipeVibe.effort != .balanced { parts.append(settings.recipeVibe.effort.label.lowercased()) }
        return parts.joined(separator: " · ")
    }

    private func servingsLabel(_ count: Int) -> String {
        let tens = count % 100, ones = count % 10
        let word = (11...14).contains(tens) ? "порций" : ones == 1 ? "порция" : (2...4).contains(ones) ? "порции" : "порций"
        return "\(count) \(word)"
    }

    private var vibeButton: some View {
        Button(action: toggleVibe) {
            HStack(spacing: 10) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(RecipeStyle.accentInk)
                    .overlay(alignment: .topTrailing) {
                        if model.settings.hasVibeChanges || !model.settings.kitchen.equipment.isEmpty || !model.settings.kitchen.allergies.isEmpty {
                            Circle().fill(RecipeStyle.accent).frame(width: 7, height: 7).offset(x: 4, y: -3)
                        }
                    }
                Text("\(Text("Вайб").fontWeight(.semibold).foregroundStyle(RecipeStyle.ink))\(Text(" · " + vibeSummary).foregroundStyle(RecipeStyle.muted))")
                    .font(RecipeStyle.font(14, relativeTo: .subheadline))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: vibe ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RecipeStyle.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .modifier(RecipeOutline(surface: vibe ? RecipeStyle.accentSoft : RecipeStyle.control,
                                    border: vibe ? RecipeStyle.accentLine : RecipeStyle.purchaseLine, radius: 14))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Вайб рецепта")
        .accessibilityValue(vibeSummary)
        .accessibilityHint(vibe ? "Свернуть настройки" : "Бюджет, время, порции и ограничения")
    }

    private func toggleVibe() {
        focusedField = nil
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            vibe.toggle()
            if vibe { moodOpen = false }
        }
    }

    private var generateButton: some View {
        Button {
            focusedField = nil
            Task { await generate() }
        } label: {
            ZStack {
                generationLabel("Собрать рецепт", image: "RecipePot", for: .dish)
                generationLabel("Подобрать блюда", image: "RecipeSearch", for: .pantry)
                if submitting {
                    RecipeButtonProgress(title: mode == .pantry ? "Подбираю…" : "Готовлю…")
                        .transition(.opacity)
                }
            }
            .font(RecipeStyle.font(16, relativeTo: .body, weight: .bold))
            .foregroundStyle(RecipeStyle.primaryInk)
            .tint(RecipeStyle.primaryInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .modifier(RecipeOutline(surface: RecipeStyle.primary, border: RecipeStyle.accentLine, radius: 16))
            .contentShape(.rect)
            .animation(modeAnimation, value: submitting)
        }
        .buttonStyle(.plain)
        .opacity(!submitting && (cooking || input.wrappedValue.trimmed.isEmpty) ? 0.62 : 1)
        .disabled(cooking || input.wrappedValue.trimmed.isEmpty)
    }

    private func generationLabel(_ title: String, image: String, for selection: RecipeRequest.Kind) -> some View {
        let shown = mode == selection && !submitting
        return Label(title, image: image)
            .opacity(shown ? 1 : 0)
            .accessibilityHidden(!shown)
    }

    private func generate() async {
        guard !cooking else { return }
        let selection = mode
        let text = input.wrappedValue.trimmed
        let list = selection == .dish ? [] : text.ingredientList
        if (selection == .dish && text.count > 100) || list.count > 20 || list.contains(where: { $0.count > 80 }) {
            feedback = selection == .dish ? "Введи название до 100 символов." : "Можно добавить до 20 продуктов, до 80 символов на название."
            return
        }
        submitting = true
        defer { submitting = false }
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
