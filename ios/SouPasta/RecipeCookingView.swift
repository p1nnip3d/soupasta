import SwiftUI

struct RecipeCookingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            pot(lifted: false)
        } else {
            PhaseAnimator([false, true]) { lifted in
                pot(lifted: lifted)
            } animation: { _ in
                .easeInOut(duration: 0.55)
            }
        }
    }

    private func pot(lifted: Bool) -> some View {
        ZStack {
            HStack(spacing: 6) {
                steam(height: 10)
                steam(height: 15)
                steam(height: 11)
            }
            .offset(y: lifted ? -31 : -23)
            .opacity(lifted ? 0.66 : 0.20)
            sprite("CookingPot")
            sprite("CookingLid")
                .offset(y: lifted ? -10 : 0)
                .rotationEffect(.degrees(lifted ? -5 : 0))
        }
        .frame(width: 82, height: 82)
    }

    private func steam(height: CGFloat) -> some View {
        Capsule()
            .fill(RecipeStyle.accent.opacity(0.66))
            .frame(width: 2, height: height)
            .rotationEffect(.degrees(12))
    }

    private func sprite(_ name: String) -> some View {
        Image(name)
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .frame(width: 82, height: 82)
    }
}

struct RecipeButtonProgress: View {
    let title: String

    var body: some View {
        HStack(spacing: 7) {
            ProgressView()
                .controlSize(.small)
                .accessibilityHidden(true)
            Text(title)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
