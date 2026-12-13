import SwiftUI
import WidgetKit

@main
struct SouPastaTimerWidgetBundle: WidgetBundle {
    var body: some Widget {
        KitchenTimerLiveActivity()
        CookingLiveActivity()
    }
}
