import ActivityKit
import SwiftUI
import UIKit
import UserNotifications

/// Kitchen timers keep running while you move between steps and screens. Each one also shows
/// on the lock screen and in the Dynamic Island, and when it ends a notification arrives
/// even if the phone is locked or the app is in the background.
@MainActor
@Observable
final class KitchenTimers {
    struct Item: Identifiable, Hashable {
        var id = UUID()
        let endsAt: Date
        let seconds: Int
        let context: String
        var label: String { StepTimers.label(seconds) }
    }

    private(set) var items: [Item] = []
    private var activities: [UUID: Activity<KitchenTimerAttributes>] = [:]

    init() {
        // Timers are not kept between launches, so lock-screen timers left from last time go away.
        let leftovers = Activity<KitchenTimerAttributes>.activities
        Task {
            for activity in leftovers {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func start(_ seconds: Int, context: String) {
        let item = Item(endsAt: .now.addingTimeInterval(TimeInterval(seconds)), seconds: seconds, context: context)
        items.append(item)
        items.sort { $0.endsAt < $1.endsAt }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        startActivity(for: item)
        Task { await schedule(item) }
        WatchSync.shared.update(timers: items)
    }

    /// A timer started on the watch: same id and end time, so both show the same countdown.
    func start(_ timer: WatchTimer) {
        guard !items.contains(where: { $0.id == timer.id }), timer.endsAt > .now else { return }
        let item = Item(id: timer.id, endsAt: timer.endsAt, seconds: timer.seconds, context: timer.context)
        items.append(item)
        items.sort { $0.endsAt < $1.endsAt }
        startActivity(for: item)
        Task { await schedule(item) }
        WatchSync.shared.update(timers: items)
    }

    func remove(id: UUID) {
        if let item = items.first(where: { $0.id == id }) { remove(item) }
    }

    func remove(_ item: Item) {
        items.removeAll { $0.id == item.id }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [item.id.uuidString])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [item.id.uuidString])
        if let activity = activities.removeValue(forKey: item.id) {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        WatchSync.shared.update(timers: items)
    }

    private func startActivity(for item: Item) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = KitchenTimerAttributes(title: item.context, label: item.label)
        let state = KitchenTimerAttributes.ContentState(startedAt: .now, endsAt: item.endsAt)
        // After the end time the system marks it stale and the widget shows «Готово!».
        // It stays on the lock screen for a few minutes more, then goes away on its own.
        let content = ActivityContent(state: state, staleDate: item.endsAt, relevanceScore: 1)
        guard let activity = try? Activity.request(attributes: attributes, content: content) else { return }
        activities[item.id] = activity
        Task {
            try? await Task.sleep(for: .seconds(max(0, item.endsAt.timeIntervalSinceNow)))
            await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(600)))
        }
    }

    private func schedule(_ item: Item) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        let content = UNMutableNotificationContent()
        content.title = "Таймер закончился"
        content.body = "\(item.context) · \(item.label)"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, item.endsAt.timeIntervalSinceNow), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: trigger))
    }
}

/// The current cooking step as a Live Activity, so it is on the lock screen and turns up in the
/// Apple Watch Smart Stack while cooking mode is open.
@MainActor
enum CookingActivity {
    private static var activity: Activity<CookingAttributes>?

    /// Cards left from a launch that ended mid-cooking go away.
    static func endLeftovers() {
        let leftovers = Activity<CookingAttributes>.activities.filter { $0.id != activity?.id }
        Task {
            for leftover in leftovers { await leftover.end(nil, dismissalPolicy: .immediate) }
        }
    }

    static func show(recipe: String, steps: [String], step: Int) {
        guard steps.indices.contains(step) else { return }
        // A Live Activity holds at most a few kilobytes, so a very long step is cut short.
        var text = steps[step]
        if text.count > 240 { text = String(text.prefix(239)) + "…" }
        let state = CookingAttributes.ContentState(step: step, text: text)
        // Below the kitchen timers, which matter more while they run.
        let content = ActivityContent(state: state, staleDate: nil, relevanceScore: 0.5)
        if let activity, activity.activityState == .active {
            Task { await activity.update(content) }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(
            attributes: CookingAttributes(title: recipe, stepCount: steps.count), content: content)
    }

    static func end() {
        guard let current = activity else { return }
        activity = nil
        Task { await current.end(nil, dismissalPolicy: .immediate) }
    }
}

/// Shows timer notifications as a banner with sound even while the app is open.
final class TimerNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = TimerNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

struct StepTimerButtons: View {
    @Environment(KitchenTimers.self) private var timers
    let text: String
    let context: String
    var large = false

    var body: some View {
        let found = StepTimers.find(in: text)
        if !found.isEmpty {
            HStack(spacing: 8) {
                ForEach(found, id: \.self) { timer in
                    Button {
                        timers.start(timer.seconds, context: context)
                    } label: {
                        Label(timer.label, systemImage: "timer")
                            .font(RecipeStyle.font(large ? 17 : 13, relativeTo: large ? .body : .footnote, weight: .bold))
                            .foregroundStyle(RecipeStyle.accentInk)
                            .padding(.horizontal, large ? 16 : 10)
                            .frame(minHeight: large ? 48 : 34)
                            .modifier(RecipeOutline(surface: RecipeStyle.accentSoft, border: RecipeStyle.accentLine, radius: large ? 24 : 17))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Запустить таймер на \(timer.label)")
                }
            }
        }
    }
}

/// Running timers, pinned to the bottom of the recipe and the cooking mode.
struct TimerBar: View {
    @Environment(KitchenTimers.self) private var timers

    var body: some View {
        if !timers.items.isEmpty {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 6) {
                    ForEach(timers.items) { item in
                        row(item, now: context.date)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
    }

    private func row(_ item: KitchenTimers.Item, now: Date) -> some View {
        let left = max(0, Int(item.endsAt.timeIntervalSince(now).rounded(.up)))
        let done = left == 0
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(done ? "Готово!" : clock(left))
                    .font(RecipeStyle.font(18, relativeTo: .headline, weight: .bold))
                    .monospacedDigit()
                Text("\(item.context) · \(item.label)")
                    .font(RecipeStyle.font(12, relativeTo: .caption))
                    .opacity(0.75)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { timers.remove(item) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Убрать таймер" : "Остановить таймер")
        }
        .foregroundStyle(done ? RecipeStyle.primaryInk : RecipeStyle.paper)
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(done ? RecipeStyle.primary : RecipeStyle.ink, in: .rect(cornerRadius: 16))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(done ? "Таймер \(item.label) закончился" : "Таймер \(item.label), осталось \(clock(left))")
    }

    private func clock(_ seconds: Int) -> String {
        let hours = seconds / 3600, minutes = seconds % 3600 / 60, rest = seconds % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

/// One big step at a time; the screen does not go dark while it is open.
struct CookingModeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recipe: Recipe
    let servings: Int
    @State private var index = 0
    @State private var showIngredients = false

    private struct Step: Hashable {
        let section: String
        let text: String
    }

    private var steps: [Step] {
        (recipe.prepSteps ?? []).map { Step(section: "Подготовка продуктов", text: $0) }
            + recipe.steps.map { Step(section: "Как приготовить", text: $0) }
    }

    /// The step on screen, on the watch and on the lock screen too.
    private func follow() {
        WatchSync.shared.cook(step: index)
        CookingActivity.show(recipe: recipe.title, steps: steps.map(\.text), step: index)
    }

    var body: some View {
        let steps = steps
        VStack(spacing: 0) {
            header(count: steps.count)
            TabView(selection: $index) {
                ForEach(Array(steps.enumerated()), id: \.offset) { position, step in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Text(step.section.uppercased())
                                .font(RecipeStyle.font(13, relativeTo: .footnote, weight: .bold))
                                .foregroundStyle(RecipeStyle.muted)
                            Text(step.text)
                                .font(RecipeStyle.font(26, relativeTo: .title, weight: .medium))
                                .foregroundStyle(RecipeStyle.ink)
                                .lineSpacing(6)
                                .fixedSize(horizontal: false, vertical: true)
                            StepTimerButtons(text: step.text, context: "Шаг \(position + 1)", large: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 24)
                    }
                    .tag(position)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            TimerBar()
            navigation(count: steps.count)
        }
        .background(RecipeStyle.paper.ignoresSafeArea())
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            WatchSync.shared.show(recipe, servings: servings)
            follow()
        }
        .onChange(of: index) { follow() }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            WatchSync.shared.cook(step: nil)
            CookingActivity.end()
        }
        .sheet(isPresented: $showIngredients) { ingredientSheet }
    }

    private func header(count: Int) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 44, height: 44)
                        .overlay { Circle().strokeBorder(RecipeStyle.line) }
                }
                .buttonStyle(.plain)
                .foregroundStyle(RecipeStyle.ink)
                .accessibilityLabel("Закрыть режим готовки")
                VStack(spacing: 2) {
                    Text(recipe.title)
                        .font(RecipeStyle.font(15, relativeTo: .headline, weight: .bold))
                        .lineLimit(1)
                    Text("Шаг \(index + 1) из \(count)")
                        .font(RecipeStyle.font(13, relativeTo: .footnote))
                        .foregroundStyle(RecipeStyle.muted)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(RecipeStyle.ink)
                Button("Продукты") { showIngredients = true }
                    .buttonStyle(QuietButtonStyle())
            }
            ProgressView(value: Double(index + 1), total: Double(max(1, count)))
                .tint(RecipeStyle.primary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func navigation(count: Int) -> some View {
        HStack(spacing: 10) {
            Button { move(-1, count: count) } label: {
                Text("Назад")
                    .font(RecipeStyle.font(17, relativeTo: .body, weight: .bold))
                    .foregroundStyle(RecipeStyle.ink)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(RecipeStyle.line) }
                    .contentShape(.rect(cornerRadius: 16))
            }
            .disabled(index == 0)
            .opacity(index == 0 ? 0.4 : 1)
            Button { move(1, count: count) } label: {
                Text(index == count - 1 ? "Готово" : "Дальше")
                    .font(RecipeStyle.font(17, relativeTo: .body, weight: .bold))
                    .foregroundStyle(RecipeStyle.primaryInk)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(RecipeStyle.primary, in: .rect(cornerRadius: 16))
                    .contentShape(.rect(cornerRadius: 16))
            }
            .layoutPriority(1)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func move(_ direction: Int, count: Int) {
        if direction > 0 && index >= count - 1 { dismiss(); return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            index = min(max(0, index + direction), count - 1)
        }
    }

    private var ingredientSheet: some View {
        NavigationStack {
            List(Array(recipe.ingredients.enumerated()), id: \.offset) { _, item in
                HStack {
                    Text(item.name)
                    Spacer()
                    Text(item.measure(scale: Double(servings) / Double(max(1, recipe.servings))))
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Продукты · \(servings) порц.")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { showIngredients = false } } }
        }
        .presentationDetents([.medium, .large])
    }
}
