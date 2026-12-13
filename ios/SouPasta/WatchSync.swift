import Foundation
import WatchConnectivity

/// Keeps the Apple Watch app up to date: the recipe on screen, the kitchen timers, and shopping
/// lists sent from a recipe. Timers started or stopped on the watch come back here.
@MainActor
final class WatchSync: NSObject {
    static let shared = WatchSync()

    private weak var timers: KitchenTimers?
    private var state = WatchState()
    private let session: WCSession? = WCSession.isSupported() ? .default : nil

    /// Whether this iPhone has a paired watch with SouPasta installed.
    var watchReady: Bool {
        guard let session, session.activationState == .activated else { return false }
        return session.isPaired && session.isWatchAppInstalled
    }

    func activate(timers: KitchenTimers) {
        self.timers = timers
        guard let session, session.delegate == nil else { return }
        session.delegate = self
        session.activate()
    }

    func show(_ recipe: Recipe, servings: Int) {
        let scale = Double(servings) / Double(max(1, recipe.servings))
        state.recipe = WatchRecipe(
            id: recipe.id, title: recipe.title, servings: servings,
            ingredients: recipe.ingredients.map { WatchIngredient(name: $0.name, amount: $0.measure(scale: scale)) },
            steps: (recipe.prepSteps ?? []) + recipe.steps)
        publish()
    }

    /// Follows the phone's cooking mode on the watch: `step` is the step on screen, nil once
    /// cooking mode closes.
    func cook(step: Int?) {
        guard state.cookingStep != step else { return }
        state.cookingStep = step
        publish(now: true)
    }

    func update(timers items: [KitchenTimers.Item]) {
        state.timers = items.map { WatchTimer(id: $0.id, endsAt: $0.endsAt, seconds: $0.seconds, context: $0.context) }
        publish()
    }

    /// Adds the recipe's ingredients to the shopping list on the watch. Delivered even if the
    /// watch is out of reach right now.
    @discardableResult
    func sendShopping(_ recipe: Recipe, servings: Int) -> Bool {
        let scale = Double(servings) / Double(max(1, recipe.servings))
        let items = recipe.ingredients.map {
            WatchShoppingItem(name: $0.name, amount: $0.measure(scale: scale), source: recipe.title, taken: false)
        }
        guard let session, watchReady, !items.isEmpty, let data = try? JSONEncoder().encode(items) else { return false }
        session.transferUserInfo([WatchKey.shopping: data])
        return true
    }

    /// `now` also messages a watch app that is open right now, which is faster than the context.
    private func publish(now: Bool = false) {
        guard let session, watchReady, let data = try? JSONEncoder().encode(state) else { return }
        try? session.updateApplicationContext([WatchKey.state: data])
        if now, session.isReachable {
            session.sendMessage([WatchKey.state: data], replyHandler: nil, errorHandler: nil)
        }
    }

    fileprivate func apply(_ command: Command) {
        switch command {
        case .start(let timer): timers?.start(timer)
        case .stop(let id): timers?.remove(id: id)
        }
    }

    fileprivate func refresh() { publish() }
}

private enum Command: Sendable {
    case start(WatchTimer)
    case stop(UUID)

    static func from(_ payload: [String: Any]) -> [Command] {
        var commands: [Command] = []
        if let data = payload[WatchKey.startTimer] as? Data,
           let timer = try? JSONDecoder().decode(WatchTimer.self, from: data) {
            commands.append(.start(timer))
        }
        if let id = (payload[WatchKey.stopTimer] as? String).flatMap(UUID.init(uuidString:)) {
            commands.append(.stop(id))
        }
        return commands
    }
}


extension WatchSync: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.refresh() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.refresh() }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let commands = Command.from(message)
        Task { @MainActor in commands.forEach(self.apply) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let commands = Command.from(userInfo)
        Task { @MainActor in commands.forEach(self.apply) }
    }
}
