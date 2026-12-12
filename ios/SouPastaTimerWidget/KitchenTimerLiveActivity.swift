import ActivityKit
import SwiftUI
import WidgetKit

private enum Palette {
    static let primary = Color(red: 0xf7 / 255, green: 0xc3 / 255, blue: 0x42 / 255)
    static let primaryInk = Color(red: 0x51 / 255, green: 0x27 / 255, blue: 0x0f / 255)
    static let paper = Color(red: 0xff / 255, green: 0xfd / 255, blue: 0xf8 / 255)
}

struct KitchenTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KitchenTimerAttributes.self) { context in
            LockScreenTimer(context: context)
                .activityBackgroundTint(Palette.paper)
                .activitySystemActionForegroundColor(Palette.primaryInk)
        } dynamicIsland: { context in
            DynamicIsland {
                // One row across the whole island, so the picture, the text and the time line up.
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            Mascot()
                                .frame(width: 50, height: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(context.attributes.title)
                                    .font(.headline)
                                    .lineLimit(1)
                                Text("Таймер · \(context.attributes.label)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Countdown(context: context)
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(width: 104, alignment: .trailing)
                        }
                        TimerProgress(context: context)
                            .tint(Palette.primary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
                }
            } compactLeading: {
                Mascot()
                    .frame(width: 30, height: 24)
            } compactTrailing: {
                Countdown(context: context)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.primary)
                    .lineLimit(1)
                    .frame(width: 46, alignment: .trailing)
            } minimal: {
                Mascot()
                    .frame(width: 24, height: 20)
            }
            .keylineTint(Palette.primary)
        }
    }
}

private struct LockScreenTimer: View {
    let context: ActivityViewContext<KitchenTimerAttributes>

    var body: some View {
        HStack(spacing: 14) {
            Mascot()
                .frame(width: 56, height: 44)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(context.attributes.title)
                            .font(.headline)
                            .lineLimit(1)
                        Text("Таймер · \(context.attributes.label)")
                            .font(.caption)
                            .foregroundStyle(Palette.primaryInk.opacity(0.7))
                    }
                    Spacer(minLength: 8)
                    Countdown(context: context)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: 110, alignment: .trailing)
                }
                TimerProgress(context: context)
                    .tint(Palette.primary)
            }
        }
        .foregroundStyle(Palette.primaryInk)
        .padding(16)
    }
}

/// The SouPasta chef star, drawn crisp at any size.
private struct Mascot: View {
    var body: some View {
        Image("Mascot")
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

/// Counts down on its own: the system redraws it every second without waking the app.
private struct Countdown: View {
    let context: ActivityViewContext<KitchenTimerAttributes>

    var body: some View {
        if context.isStale || context.state.endsAt <= .now {
            Text("Готово!")
        } else {
            Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct TimerProgress: View {
    let context: ActivityViewContext<KitchenTimerAttributes>

    var body: some View {
        if context.isStale || context.state.endsAt <= .now {
            ProgressView(value: 1)
        } else {
            ProgressView(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
        }
    }
}
