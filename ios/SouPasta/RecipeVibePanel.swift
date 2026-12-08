import SwiftUI

struct RecipeVibePanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    let onClose: () -> Void
    let onKitchen: () -> Void

    private var settings: RecipeSettings { model.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Вайб рецепта")
                    .font(RecipeStyle.font(15, relativeTo: .headline, weight: .semibold))
                    .foregroundStyle(RecipeStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if settings.hasVibeChanges {
                    Button("Сбросить", action: reset)
                        .font(RecipeStyle.font(12, relativeTo: .footnote))
                        .foregroundStyle(RecipeStyle.accent)
                        .frame(minHeight: 44)
                }
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(RecipeStyle.muted)
                        .frame(width: 44, height: 44)
                        .background(RecipeStyle.control, in: .circle)
                        .overlay { Circle().strokeBorder(RecipeStyle.line).allowsHitTesting(false) }
                }
                .accessibilityLabel("Закрыть настройки рецепта")
            }

            fields {
                menu("Время", value: settings.maxTime.map { "До \($0) минут" } ?? "Любое время") {
                    menuOption("Любое время", selected: settings.maxTime == nil) { update(\.maxTime, to: nil) }
                    ForEach([15, 30, 45], id: \.self) { minutes in
                        menuOption("До \(minutes) минут", selected: settings.maxTime == minutes) { update(\.maxTime, to: minutes) }
                    }
                }
                menu("Порции", value: settings.servings.formatted()) {
                    ForEach(1...4, id: \.self) { servings in
                        menuOption(servings.formatted(), selected: settings.servings == servings) { update(\.servings, to: servings) }
                    }
                }
            }

            group("Ограничения") {
                fields {
                    diet("Без мяса", value: "vegetarian")
                    diet("Без молочного", value: "dairyFree")
                    diet("Без глютена", value: "glutenFree")
                }
            }

            Rectangle().fill(RecipeStyle.line).frame(height: 1).accessibilityHidden(true)

            group("Бюджет") {
                fields {
                    ForEach(RecipeSettings.Vibe.Budget.allCases) { budget in
                        option(budget.label, selected: settings.recipeVibe.budget == budget) {
                            update(\.recipeVibe.budget, to: budget)
                        }
                    }
                }
            }
            group("Сколько усилий") {
                fields {
                    ForEach(RecipeSettings.Vibe.Effort.allCases) { effort in
                        option(effort.label, selected: settings.recipeVibe.effort == effort) {
                            update(\.recipeVibe.effort, to: effort)
                        }
                    }
                }
            }

            Button(action: onKitchen) {
                Text("Моя кухня · приборы и аллергии")
                    .font(RecipeStyle.font(13, relativeTo: .footnote, weight: .semibold))
                    .foregroundStyle(RecipeStyle.accentInk)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .modifier(RecipeOutline(surface: RecipeStyle.control, radius: 9))
            }
        }
        .padding(12)
        .modifier(RecipeOutline(surface: RecipeStyle.panel, radius: 14))
        .buttonStyle(.plain)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(RecipeStyle.font(12, relativeTo: .footnote, weight: .semibold))
                .foregroundStyle(RecipeStyle.muted)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func fields<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 6))
        return layout(content)
    }

    private func menu<Options: View>(_ title: String, value: String, @ViewBuilder options: () -> Options) -> some View {
        group(title) {
            Menu(content: options) {
                HStack(spacing: 4) {
                    Text(value).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .font(RecipeStyle.font(13, relativeTo: .footnote))
                .foregroundStyle(RecipeStyle.ink)
                .padding(.horizontal, 9)
                .frame(minHeight: 44)
                .modifier(RecipeOutline(surface: RecipeStyle.surface, radius: 9))
            }
            .accessibilityLabel(title)
            .accessibilityValue(value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func menuOption(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if selected { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private func diet(_ title: String, value: String) -> some View {
        option(title, selected: settings.diets.contains(value), pill: true) {
            var values = settings.diets
            if let index = values.firstIndex(of: value) { values.remove(at: index) }
            else { values.append(value) }
            update(\.diets, to: values)
        }
    }

    private func option(_ title: String, selected: Bool, pill: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(RecipeStyle.font(12, relativeTo: .footnote, weight: .semibold))
                .foregroundStyle(selected ? RecipeStyle.accentInk : RecipeStyle.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 3)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, minHeight: 44)
                .modifier(RecipeOutline(surface: selected ? RecipeStyle.accentSoft : RecipeStyle.control,
                                        border: selected ? RecipeStyle.accentLine : RecipeStyle.line,
                                        radius: pill ? 22 : 10))
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func update<Value>(_ field: WritableKeyPath<RecipeSettings, Value>, to value: Value) {
        var newValue = settings
        newValue[keyPath: field] = value
        model.saveSettings(newValue)
    }

    private func reset() {
        var initial = RecipeSettings()
        initial.kitchen = settings.kitchen
        model.saveSettings(initial)
    }
}
