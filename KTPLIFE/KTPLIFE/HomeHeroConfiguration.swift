import SwiftUI

enum HomeHeroConfiguration {
    static let titleHorizontalInset: CGFloat = 20
    static let titleBottomInset: CGFloat = 16

    /// Device-width breakpoints keep height independent from the artwork width.
    static func height(for viewportSize: CGSize) -> CGFloat {
        min(max(viewportSize.width * 0.85, 260), 420)
    }
}
