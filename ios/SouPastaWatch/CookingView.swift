import SwiftUI

/// The recipe's steps one per page; the Digital Crown moves between them. The basket in the
/// corner opens the ingredients from any step.
struct CookingView: View {
    @Environment(WatchStore.self) private var store
    let recipe: WatchRecipe
    @State private var index = 0

    var body: some View {
        TabView(selection: $index) {
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { position, step in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Шаг \(position + 1) из \(recipe.steps.count)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WatchPalette.primary)
                        Text(step)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(StepTimers.find(in: step), id: \.self) { timer in
                            Button {
                                store.startTimer(seconds: timer.seconds, context: "Шаг \(position + 1)")
                            } label: {
                                Label(timer.label, systemImage: "timer")
                                    .font(.headline)
                                    .foregroundStyle(WatchPalette.primaryInk)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityLabel("Запустить таймер на \(timer.label)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .tag(position)
            }
        }
        .tabViewStyle(.verticalPage)
        .onAppear { followPhone() }
        .onChange(of: store.cookingStep) { followPhone() }
        .navigationTitle(recipe.title)
        .toolbar {
            if !recipe.ingredients.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        IngredientsList(recipe: recipe)
                    } label: {
                        Image(systemName: "basket")
                    }
                    .accessibilityLabel("Продукты")
                }
            }
        }
    }
}

extension CookingView {
    /// Shows the step that is on the phone's screen while the phone is in cooking mode.
    private func followPhone() {
        guard let step = store.cookingStep, recipe.steps.indices.contains(step), step != index else { return }
        withAnimation { index = step }
    }
}

private struct IngredientsList: View {
    let recipe: WatchRecipe

    var body: some View {
        List(recipe.ingredients, id: \.self) { item in
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                if !item.amount.isEmpty {
                    Text(item.amount).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Продукты · \(recipe.servings) порц.")
    }
}
