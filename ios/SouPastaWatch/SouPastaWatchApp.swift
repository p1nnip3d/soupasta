import SwiftUI

@main
struct SouPastaWatchApp: App {
    @State private var store = WatchStore()

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(store)
                .tint(WatchPalette.primary)
        }
    }
}

enum WatchPalette {
    static let primary = Color(red: 0xf7 / 255, green: 0xc3 / 255, blue: 0x42 / 255)
    static let primaryInk = Color(red: 0x51 / 255, green: 0x27 / 255, blue: 0x0f / 255)
}

struct WatchRootView: View {
    @Environment(WatchStore.self) private var store
    @State private var path: [Route] = []

    enum Route: Hashable { case cooking, shopping, timers }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    if let recipe = store.recipe {
                        NavigationLink(value: Route.cooking) {
                            row(icon: "frying.pan.fill", title: "Готовить", detail: recipe.title)
                        }
                    } else {
                        row(icon: "frying.pan", title: "Готовить", detail: "Открой рецепт на iPhone")
                            .foregroundStyle(.secondary)
                    }
                    NavigationLink(value: Route.shopping) {
                        let left = store.shopping.filter { !$0.taken }.count
                        row(icon: "cart.fill", title: "Покупки",
                            detail: store.shopping.isEmpty ? "Список пуст" : left == 0 ? "Всё взято" : "Осталось \(left)")
                    }
                    NavigationLink(value: Route.timers) {
                        row(icon: "timer", title: "Таймеры", detail: timersDetail)
                    }
                } header: {
                    HStack(spacing: 6) {
                        Image("Mascot").resizable().interpolation(.none).scaledToFit().frame(width: 34, height: 26)
                        Text("SouPasta").font(.headline).foregroundStyle(WatchPalette.primary)
                    }
                    .textCase(nil)
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .cooking:
                    if let recipe = store.recipe { CookingView(recipe: recipe) }
                case .shopping: ShoppingView()
                case .timers: TimersView()
                }
            }
        }
        // Cooking mode on the phone opens it here too, and closing it there closes it here.
        .onAppear { followPhone(store.cookingStep != nil) }
        .onChange(of: store.cookingStep != nil) { _, cooking in followPhone(cooking) }
    }

    private func followPhone(_ cooking: Bool) {
        if cooking, store.recipe != nil, path != [.cooking] {
            path = [.cooking]
        } else if !cooking, path.contains(.cooking) {
            path = []
        }
    }

    private var timersDetail: String {
        let running = store.timers.filter { $0.endsAt > .now }
        guard let next = running.first else { return store.timers.isEmpty ? "Нет таймеров" : "Готово!" }
        return running.count == 1 ? "Ещё \(Self.clock(next.endsAt.timeIntervalSinceNow))" : "Запущено: \(running.count)"
    }

    static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.up)))
        return seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds % 3600 / 60, seconds % 60)
                               : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func row(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(WatchPalette.primary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline)
                Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}
