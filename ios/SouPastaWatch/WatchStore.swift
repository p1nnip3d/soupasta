import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// The watch side: what the phone sent (the recipe on screen and the timers) and the shopping list.
/// The list lives on the watch, so ticking items off works without the phone nearby.
@MainActor
@Observable
final class WatchStore: NSObject {
    private(set) var recipe: WatchRecipe?
    /// The step on the phone's screen while it is in cooking mode; nil otherwise.
    private(set) var cookingStep: Int?
    private(set) var timers: [WatchTimer] = []
    private(set) var shopping: [WatchShoppingItem] = []

    @ObservationIgnored private let session: WCSession? = WCSession.isSupported() ? .default : nil
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var alarms: [UUID: Task<Void, Never>] = [:]

    override init() {
        super.init()
        if let data = defaults.data(forKey: "state"), let state = try? JSONDecoder().decode(WatchState.self, from: data) {
            recipe = state.recipe
            timers = state.timers.filter { $0.endsAt > .now.addingTimeInterval(-600) }
        }
        if let data = defaults.data(forKey: "shopping"),
           let items = try? JSONDecoder().decode([WatchShoppingItem].self, from: data) {
            shopping = items
        }
        scheduleAlarms()
        session?.delegate = self
        session?.activate()
    }

    // MARK: Timers

    func startTimer(seconds: Int, context: String) {
        let timer = WatchTimer(id: UUID(), endsAt: .now.addingTimeInterval(TimeInterval(seconds)), seconds: seconds, context: context)
        timers.append(timer)
        timers.sort { $0.endsAt < $1.endsAt }
        WKInterfaceDevice.current().play(.start)
        scheduleAlarms()
        saveState()
        guard let data = try? JSONEncoder().encode(timer) else { return }
        send([WatchKey.startTimer: data])
    }

    func stopTimer(_ timer: WatchTimer) {
        timers.removeAll { $0.id == timer.id }
        scheduleAlarms()
        saveState()
        send([WatchKey.stopTimer: timer.id.uuidString])
    }

    /// Taps the wrist when a timer ends while the app is open. With the app closed, the
    /// phone's notification and the Live Activity on the watch take over.
    private func scheduleAlarms() {
        alarms.values.forEach { $0.cancel() }
        alarms = [:]
        for timer in timers where timer.endsAt > .now {
            alarms[timer.id] = Task { [endsAt = timer.endsAt] in
                try? await Task.sleep(for: .seconds(endsAt.timeIntervalSinceNow))
                guard !Task.isCancelled else { return }
                WKInterfaceDevice.current().play(.notification)
            }
        }
    }

    // MARK: Shopping

    func toggle(_ item: WatchShoppingItem) {
        guard let index = shopping.firstIndex(where: { $0.id == item.id }) else { return }
        shopping[index].taken.toggle()
        WKInterfaceDevice.current().play(.click)
        saveShopping()
    }

    func clearTaken() {
        shopping.removeAll(where: \.taken)
        saveShopping()
    }

    func clearAll() {
        shopping = []
        saveShopping()
    }

    private func add(_ items: [WatchShoppingItem]) {
        for item in items {
            if let index = shopping.firstIndex(where: { $0.id == item.id }) {
                shopping[index] = item
            } else {
                shopping.append(item)
            }
        }
        WKInterfaceDevice.current().play(.success)
        saveShopping()
    }

    // MARK: Phone

    private func send(_ payload: [String: Any]) {
        guard let session, session.activationState == .activated else { return }
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil) { _ in session.transferUserInfo(payload) }
        } else {
            session.transferUserInfo(payload)
        }
    }

    fileprivate func receive(state: WatchState) {
        recipe = state.recipe
        cookingStep = state.recipe == nil ? nil : state.cookingStep
        // Keep timers just started here until the phone confirms them.
        let pending = timers.filter { local in
            !state.timers.contains { $0.id == local.id } && local.endsAt > .now && Date.now.timeIntervalSince(local.endsAt.addingTimeInterval(-TimeInterval(local.seconds))) < 10
        }
        timers = (state.timers + pending).sorted { $0.endsAt < $1.endsAt }
        scheduleAlarms()
        saveState()
    }

    fileprivate func receive(shopping items: [WatchShoppingItem]) {
        add(items)
    }

    private func saveState() {
        // The cooking step is not kept: after a relaunch the phone sends it again if still cooking.
        if let data = try? JSONEncoder().encode(WatchState(recipe: recipe, timers: timers)) { defaults.set(data, forKey: "state") }
    }

    private func saveShopping() {
        if let data = try? JSONEncoder().encode(shopping) { defaults.set(data, forKey: "shopping") }
    }
}

private enum Incoming: Sendable {
    case state(WatchState)
    case shopping([WatchShoppingItem])

    static func from(_ payload: [String: Any]) -> [Incoming] {
        var result: [Incoming] = []
        if let data = payload[WatchKey.state] as? Data, let state = try? JSONDecoder().decode(WatchState.self, from: data) {
            result.append(.state(state))
        }
        if let data = payload[WatchKey.shopping] as? Data,
           let items = try? JSONDecoder().decode([WatchShoppingItem].self, from: data) {
            result.append(.shopping(items))
        }
        return result
    }
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let incoming = Incoming.from(session.receivedApplicationContext)
        Task { @MainActor in self.handle(incoming) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let incoming = Incoming.from(applicationContext)
        Task { @MainActor in self.handle(incoming) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let incoming = Incoming.from(message)
        Task { @MainActor in self.handle(incoming) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let incoming = Incoming.from(userInfo)
        Task { @MainActor in self.handle(incoming) }
    }

    private func handle(_ incoming: [Incoming]) {
        for item in incoming {
            switch item {
            case .state(let state): receive(state: state)
            case .shopping(let items): receive(shopping: items)
            }
        }
    }
}
