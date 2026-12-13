import ActivityKit
import Foundation

/// Cooking mode on the lock screen, in the Dynamic Island and in the Apple Watch Smart Stack:
/// the step on screen in the app. Shared by the app (which starts, updates and ends it) and the
/// widget extension (which draws it).
struct CookingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// The step on screen, counted from 0.
        var step: Int
        var text: String
    }

    /// The recipe being cooked.
    var title: String
    var stepCount: Int
}
