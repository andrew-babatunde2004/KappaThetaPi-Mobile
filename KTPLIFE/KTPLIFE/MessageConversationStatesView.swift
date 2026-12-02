import SwiftUI

struct MessageDeleteConfirmationOverlay: View {
    @Environment(\.colorScheme) private var colorScheme
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        ZStack {
            Button(action: cancel) {
                Color.clear
            }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(colorScheme == .dark ? 0.16 : 0.09))
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .accessibilityLabel("Cancel deletion")

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Delete Message?")
                        .font(AppFont.title(20))
                        .foregroundStyle(AppSystemColor.primaryLabel)

                    Text("This removes the message for everyone in the conversation.")
                        .font(AppFont.subheadline())
                        .foregroundStyle(AppSystemColor.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button("Cancel", action: cancel)
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)

                    Button("Delete", role: .destructive, action: confirm)
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(22)
            .frame(maxWidth: 320)
            .background(
                AppSystemColor.elevatedBackground,
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AppSystemColor.separator.opacity(0.40), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.16), radius: 22, y: 10)
            .padding(28)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

struct ConversationEmptyState: View {
    let thread: MessageThread

    var body: some View {
        ContentUnavailableView(
            "No messages yet",
            systemImage: thread.isGroup ? "person.3" : "bubble.left.and.bubble.right",
            description: Text("Send the first message to start this conversation.")
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("No messages in \(thread.displayName)")
    }
}

struct ConversationLoadFailure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ContentUnavailableView(
                "Conversation unavailable",
                systemImage: "exclamationmark.bubble",
                description: Text(message)
            )

            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Group identity, participants, and an invitation action for chat administrators.
