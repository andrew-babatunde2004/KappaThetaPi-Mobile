import SwiftUI

enum MessageDesign {
    static func background(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.background
    }

    static func card(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.elevatedBackground
    }

    static func primary(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.primaryLabel
    }

    static func secondary(for colorScheme: ColorScheme) -> Color {
        primary(for: colorScheme).opacity(0.72)
    }

    static func muted(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.secondaryLabel
    }

    static func border(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.separator.opacity(colorScheme == .dark ? 0.42 : 0.30)
    }

    static func shadow(for colorScheme: ColorScheme) -> Color {
        Color.black.opacity(colorScheme == .dark ? 0.12 : 0.035)
    }

    static func avatarBackground(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.insetBackground
    }

    static func input(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.insetBackground
    }

    static func sentBubble(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.primaryLabel.opacity(colorScheme == .dark ? 0.17 : 0.08)
    }

    static func selectionTint(for colorScheme: ColorScheme) -> Color {
        AppSystemColor.primaryLabel.opacity(colorScheme == .dark ? 0.18 : 0.12)
    }

    static var sendForeground: Color {
        AppSystemColor.background
    }
}

struct MessageBubbleSurface: ViewModifier {
    let isSentByCurrentUser: Bool
    let colorScheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .background(
                isSentByCurrentUser
                    ? MessageDesign.sentBubble(for: colorScheme)
                    : MessageDesign.card(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(MessageDesign.border(for: colorScheme), lineWidth: 1)
            }
    }
}

struct MessageComposerFieldSurface: ViewModifier {
    let colorScheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .background(
                MessageDesign.input(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(MessageDesign.border(for: colorScheme), lineWidth: 1)
            }
    }
}

struct MessageSendButtonSurface: ViewModifier {
    let canSend: Bool

    func body(content: Content) -> some View {
        content.background(
            canSend ? AppSystemColor.primaryLabel : AppSystemColor.secondaryLabel,
            in: Circle()
        )
    }
}

struct MessageTimelineActionSurface: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

func messagesErrorMessage(for error: Error) -> String {
    if case AuthManagerError.notAuthenticated = error {
        return "Sign in with SSO to load messages."
    }

    if case KTPAPIError.missingAccessToken = error {
        return "Sign in with SSO to load messages."
    }

    if case KTPAPIError.badStatusCode(let statusCode, _) = error {
        if statusCode == 401 || statusCode == 403 {
            return "Your message access has expired. Sign out and sign in again."
        }

        return "Messages are temporarily unavailable. Please try again later."
    }

    if case KTPAPIError.decodeFailed(_) = error {
        return "Messages returned an unsupported response. Please try again later."
    }

    return "Could not load messages. Please check your connection and try again."
}

func messageSendErrorMessage(for error: Error) -> String {
    if case AuthManagerError.notAuthenticated = error {
        return "Sign in with SSO before sending a message."
    }

    if case KTPAPIError.missingAccessToken = error {
        return "Sign in with SSO before sending a message."
    }

    if case KTPAPIError.badStatusCode(let statusCode, _) = error {
        if statusCode == 401 || statusCode == 403 {
            return "Your message access has expired. Sign out and sign in again."
        }

        return "The server could not send this message. Your conversation is still available—please try again."
    }

    return "The message could not be sent. Check your connection and try again."
}

extension Date {
    var relativeMessageTime: String {
        if Calendar.current.isDateInToday(self) {
            return formatted(date: .omitted, time: .shortened)
        }

        if Calendar.current.isDateInYesterday(self) {
            return "Yesterday"
        }

        return formatted(date: .abbreviated, time: .omitted)
    }
}

#if DEBUG
#Preview("Message Threads") {
    NavigationStack {
        MessageThreadsView()
            .padding(20)
            .background(AppTab.messages.theme.previewBackground())
            .navigationDestination(for: MessageThread.self) { thread in
                MessageConversationView(thread: thread)
            }
    }
    .environmentObject(AuthManager.previewSignedOut)
    .environmentObject(AvatarRepository())
    .environmentObject(MessageAttachmentThumbnailRepository())
}
#endif
