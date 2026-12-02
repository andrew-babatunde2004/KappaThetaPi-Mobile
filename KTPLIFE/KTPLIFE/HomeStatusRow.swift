import SwiftUI

struct HomeStatusRow: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(HomeDesign.accent)
                .frame(width: 38, height: 38)
                .background(HomeDesign.accent.opacity(0.10), in: Circle())

            Text(title)
                .font(.subheadline)
                .foregroundStyle(HomeDesign.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
