import SwiftUI

struct HomePageControl: View {
    let pageCount: Int
    let selectedPage: Int
    let reduceTransparency: Bool

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<pageCount, id: \.self) { index in
                Capsule()
                    .fill(
                        index == selectedPage
                            ? HomeDesign.primaryText
                            : HomeDesign.primaryText.opacity(reduceTransparency ? 0.60 : 0.35)
                    )
                    .frame(width: index == selectedPage ? 18 : 6, height: 6)
            }
        }
        .animation(.smooth(duration: 0.25), value: selectedPage)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Slide \(selectedPage + 1) of \(pageCount)")
    }
}
