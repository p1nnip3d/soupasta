import SwiftUI

/// Kitchen timers, shared with the iPhone: start one here or there, it shows on both.
struct TimersView: View {
    @Environment(WatchStore.self) private var store
    private let presets = [1, 3, 5, 10, 15, 20, 30, 45, 60]

    var body: some View {
        List {
            if !store.timers.isEmpty {
                Section {
                    ForEach(store.timers) { timer in
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let done = timer.endsAt <= context.date
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(done ? "Готово!" : WatchRootView.clock(timer.endsAt.timeIntervalSince(context.date)))
                                        .font(.system(.title2, design: .rounded).weight(.bold))
                                        .monospacedDigit()
                                        .foregroundStyle(done ? WatchPalette.primary : .primary)
                                    Text("\(timer.context) · \(timer.label)")
                                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Button { store.stopTimer(timer) } label: {
                                    Image(systemName: "xmark")
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.circle)
                                .accessibilityLabel(done ? "Убрать таймер" : "Остановить таймер")
                            }
                        }
                    }
                }
            }
            Section("Новый таймер") {
                ForEach(presets, id: \.self) { minutes in
                    Button {
                        store.startTimer(seconds: minutes * 60, context: "Таймер")
                    } label: {
                        Label(StepTimers.label(minutes * 60), systemImage: "plus.circle.fill")
                    }
                }
            }
        }
        .navigationTitle("Таймеры")
    }
}
