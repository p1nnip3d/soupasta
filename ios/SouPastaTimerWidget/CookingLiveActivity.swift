import ActivityKit
import SwiftUI
import WidgetKit

/// The step on screen in cooking mode. On the Apple Watch it sits in the Smart Stack, and a tap
/// opens SouPasta there.
struct CookingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CookingAttributes.self) { context in
            CookingCard(context: context)
                .activityBackgroundTint(Palette.paper)
                .activitySystemActionForegroundColor(Palette.primaryInk)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Mascot()
                                .frame(width: 50, height: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(context.attributes.title)
                                    .font(.headline)
                                    .lineLimit(1)
                                StepNumber(context: context)
                                    .font(.caption)
                                    .foregroundStyle(Palette.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Text(context.state.text)
                            .font(.subheadline)
                            .lineLimit(3)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
                }
            } compactLeading: {
                Mascot()
                    .frame(width: 30, height: 24)
            } compactTrailing: {
                Text("\(context.state.step + 1)/\(context.attributes.stepCount)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.primary)
                    .monospacedDigit()
            } minimal: {
                Mascot()
                    .frame(width: 24, height: 20)
            }
            .keylineTint(Palette.primary)
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct CookingCard: View {
    @Environment(\.activityFamily) private var family
    let context: ActivityViewContext<CookingAttributes>

    var body: some View {
        if family == .small {
            // Apple Watch Smart Stack: little room, so the step text comes first.
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Mascot()
                        .frame(width: 24, height: 18)
                    StepNumber(context: context)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Palette.primary)
                }
                Text(context.state.text)
                    .font(.caption)
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: 14) {
                Mascot()
                    .frame(width: 56, height: 44)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(context.attributes.title)
                            .font(.headline)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        StepNumber(context: context)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Palette.primaryInk.opacity(0.7))
                    }
                    Text(context.state.text)
                        .font(.subheadline)
                        .lineLimit(3)
                }
            }
            .foregroundStyle(Palette.primaryInk)
            .padding(16)
        }
    }
}

private struct StepNumber: View {
    let context: ActivityViewContext<CookingAttributes>

    var body: some View {
        Text("Шаг \(context.state.step + 1) из \(context.attributes.stepCount)")
            .lineLimit(1)
    }
}
