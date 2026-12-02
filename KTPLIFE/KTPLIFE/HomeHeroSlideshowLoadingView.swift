import SwiftUI

struct HomeHeroSlideshowLoadingView: View {
    let height: CGFloat

    var body: some View {
        AppSystemColor.elevatedBackground
            .overlay { ProgressView("Loading chapter highlights...") }
            .frame(height: height)
            .frame(maxWidth: .infinity)
    }
}
