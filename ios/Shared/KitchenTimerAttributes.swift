import ActivityKit
import Foundation

/// A kitchen timer on the lock screen and in the Dynamic Island.
/// Shared by the app (which starts and ends it) and the widget extension (which draws it).
struct KitchenTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var endsAt: Date
    }

    /// The recipe the timer belongs to.
    var title: String
    /// How long the timer runs, e.g. "6 мин".
    var label: String
}
