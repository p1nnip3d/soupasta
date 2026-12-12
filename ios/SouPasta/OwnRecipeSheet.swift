import SwiftUI

/// "Свой рецепт": add a family recipe by pasting it, or one from another site by its link.
struct OwnRecipeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var onAdded: (Recipe) -> Void

    private enum Mode: String, CaseIterable, Identifiable {
        case link = "По ссылке"
        case text = "Текстом"
        var id: Self { self }
    }

    @State private var mode = Mode.link
    @State private var link = ""
    @State private var text = ""
    @State private var servings = 2
    @State private var working = false
    @State private var message = ""
    @FocusState private var focused: Bool

    private let textLimit = 6000

    private var validLink: Bool {
        guard let url = URL(string: link.trimmed), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host(), host.contains(".") else { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Как добавить", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    if mode == .link {
                        TextField("https://сайт.ru/recept", text: $link)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focused)
                    } else {
                        TextField("Название, продукты с количеством и как готовить", text: $text, axis: .vertical)
                            .lineLimit(8...16)
                            .focused($focused)
                    }
                } header: {
                    Text(mode == .link ? "Ссылка на рецепт" : "Рецепт целиком")
                } footer: {
                    Text("SouPasta разложит рецепт по шагам и посчитает продукты для корзины. Сам рецепт не придумывается заново.")
                }
                Section {
                    Stepper("Порций: \(servings)", value: $servings, in: 1...12)
                }
                if !message.isEmpty {
                    Section { Text(message).foregroundStyle(RecipeStyle.error) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(RecipeStyle.paper)
            .navigationTitle("Свой рецепт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() }.disabled(working) }
                ToolbarItem(placement: .confirmationAction) {
                    if working { ProgressView() } else { Button("Добавить") { Task { await add() } }.fontWeight(.semibold) }
                }
            }
            .onChange(of: mode) { message = "" }
            .onAppear { focused = true }
        }
        .interactiveDismissDisabled(working)
    }

    private func add() async {
        message = ""
        let pasted = String(text.trimmed.prefix(textLimit))
        if mode == .link && !validLink {
            message = "Вставь ссылку на страницу с рецептом, она начинается с https://"
            return
        }
        if mode == .text && pasted.count < 40 {
            message = "Напиши рецепт целиком: продукты с количеством и как готовить."
            return
        }
        focused = false
        working = true
        defer { working = false }
        do {
            if let recipe = try await model.importRecipe(url: mode == .link ? link.trimmed : nil,
                                                         text: mode == .text ? pasted : nil, servings: servings) {
                dismiss()
                onAdded(recipe)
            }
        } catch {
            message = error.localizedDescription
        }
    }
}
