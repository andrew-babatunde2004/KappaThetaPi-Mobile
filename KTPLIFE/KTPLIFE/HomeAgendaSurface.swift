import SwiftUI

struct HomeAgendaSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                AppSystemColor.elevatedBackground,
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AppSystemColor.separator.opacity(0.35), lineWidth: 1)
            }

    }
}
