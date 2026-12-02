import SwiftUI

struct HomeSectionHeader: View {
    let title: String
    var eyebrow: String?
    var trailingText: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                if let eyebrow {
                    Text(eyebrow)
                        .font(.caption)
                        .tracking(1.3)
                        .foregroundStyle(HomeDesign.accent)
                }

                Text(title)
                    .font(.title3)
                    .foregroundStyle(HomeDesign.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .allowsTightening(true)
            }

            Spacer(minLength: 12)

            if let trailingText {
                Text(trailingText)
                    .font(.caption)
                    .tracking(0.5)
                    .foregroundStyle(HomeDesign.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(HomeDesign.accent.opacity(0.10), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
