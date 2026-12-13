import Foundation

/// What the phone and the watch tell each other. Shared by the iPhone app and the watch app.

struct WatchTimer: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let endsAt: Date
    let seconds: Int
    let context: String
    var label: String { StepTimers.label(seconds) }
}

struct WatchIngredient: Codable, Hashable, Sendable {
    let name: String
    let amount: String
}

struct WatchRecipe: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let servings: Int
    let ingredients: [WatchIngredient]
    let steps: [String]
}

struct WatchShoppingItem: Codable, Hashable, Identifiable, Sendable {
    let name: String
    let amount: String
    /// The recipe the item came from.
    let source: String
    var taken: Bool

    var id: String { source + "|" + name.lowercased() }
}

/// The phone's current state: the recipe on screen, the running kitchen timers and, while the
/// phone is in cooking mode, the step on its screen.
struct WatchState: Codable, Equatable, Sendable {
    var recipe: WatchRecipe?
    var timers: [WatchTimer] = []
    /// The step shown in cooking mode on the phone; nil when the phone is not cooking.
    var cookingStep: Int?
}

enum WatchKey {
    /// Phone → watch, application context: an encoded `WatchState`.
    static let state = "state"
    /// Phone → watch, queued: encoded `[WatchShoppingItem]` to add to the list.
    static let shopping = "shopping"
    /// Watch → phone: an encoded `WatchTimer` started on the watch.
    static let startTimer = "startTimer"
    /// Watch → phone: the id of a timer stopped on the watch.
    static let stopTimer = "stopTimer"
}
