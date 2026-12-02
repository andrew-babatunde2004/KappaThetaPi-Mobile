import SwiftUI

struct AuthenticatedMessageAvatar: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var avatarRepository: AvatarRepository
    let sender: MessageSender
    let size: CGFloat
    let apiService: KTPAPIService

    @State private var image: UIImage?

    private var initials: String {
        let value = String(sender.name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased()
        return value.isEmpty ? "KT" : value
    }

    var body: some View {
        ZStack {
            Circle().fill(MessageDesign.avatarBackground(for: colorScheme))

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(initials)
                    .font(AppFont.caption(weight: .bold))
                    .foregroundStyle(MessageDesign.primary(for: colorScheme))
            }
        }
        .clipShape(Circle())
        .task(id: "\(sender.id ?? sender.imageURL?.absoluteString ?? sender.name)-\(Int(size * displayScale))") {
            await loadImage()
        }
        .accessibilityLabel("\(sender.name) profile picture")
    }

    @MainActor
    private func loadImage() async {
        let sourceID = sender.id ?? sender.imageURL?.absoluteString ?? sender.name
        let avatar = await avatarRepository.image(
            for: sourceID,
            pointSize: size,
            displayScale: displayScale,
            loadData: {
                if let imageURL = sender.imageURL {
                    return try await URLSession.shared.data(from: imageURL).0
                }

                guard let senderID = sender.id else { throw URLError(.badURL) }
                return try await apiService.fetchProfilePictureData(for: senderID)
            }
        )
        guard !Task.isCancelled else { return }
        image = avatar
    }
}

struct MessageOfflineBanner: View {
    @Environment(\.colorScheme) private var colorScheme
    let message: String

    var body: some View {
        Label(message, systemImage: "arrow.triangle.2.circlepath.icloud")
            .font(AppFont.footnote(weight: .medium))
            .foregroundStyle(MessageDesign.secondary(for: colorScheme))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
}

struct MessagesStatusCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let message: String

    var body: some View {
        Text(message)
            .font(AppFont.subheadline())
            .foregroundStyle(MessageDesign.secondary(for: colorScheme))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 20)
    }
}
