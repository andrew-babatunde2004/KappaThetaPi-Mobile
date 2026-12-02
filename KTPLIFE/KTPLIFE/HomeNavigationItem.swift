import SwiftUI

struct HomeNavigationItem: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.body)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(AppSystemColor.primaryLabel)
                    .frame(width: 38, height: 38)
                    .background(AppSystemColor.insetBackground, in: Circle())

                Text(title)
                    .font(.footnote)
                    .foregroundStyle(HomeDesign.primaryText)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 82)
            .background(
                AppSystemColor.elevatedBackground,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(AppSystemColor.separator.opacity(0.30), lineWidth: 1)
            }

            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(title)")
    }
}
