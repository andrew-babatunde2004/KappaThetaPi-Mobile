import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct MessageReplyPreview: View {
    @Environment(\.colorScheme) private var colorScheme
    let replyTo: MessageReplyReference

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Capsule()
                .fill(MessageDesign.primary(for: colorScheme).opacity(0.55))
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 2) {
                if let name = replyTo.senderDisplayName, !name.isEmpty {
                    Text(name)
                        .font(AppFont.caption(weight: .semibold))
                        .foregroundStyle(MessageDesign.primary(for: colorScheme))
                }

                Text(replyTo.preview)
                    .font(AppFont.caption())
                    .foregroundStyle(MessageDesign.muted(for: colorScheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MessageDesign.input(for: colorScheme).opacity(0.72), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reply to \(replyTo.senderDisplayName ?? "message"): \(replyTo.preview)")
    }
}

struct MessageReplyComposerPreview: View {
    @Environment(\.colorScheme) private var colorScheme
    let replyTo: MessageReplyReference
    let cancel: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "arrowshape.turn.up.left.fill")
                .font(AppFont.footnote(weight: .semibold))
                .foregroundStyle(MessageDesign.primary(for: colorScheme))
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text("Replying to \(replyTo.senderDisplayName ?? "message")")
                    .font(AppFont.caption(weight: .semibold))
                    .foregroundStyle(MessageDesign.primary(for: colorScheme))

                Text(replyTo.preview)
                    .font(AppFont.caption())
                    .foregroundStyle(MessageDesign.muted(for: colorScheme))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button(action: cancel) {
                Image(systemName: "xmark.circle.fill")
                    .font(AppFont.subheadline())
                    .foregroundStyle(MessageDesign.muted(for: colorScheme))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel reply")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(MessageDesign.card(for: colorScheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(MessageDesign.border(for: colorScheme), lineWidth: 1)
        }
    }
}

struct MessageReactionDetailsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let details: MessageReactionDetails

    private var namedUsers: [MessageReactionUser] {
        details.reaction.users.filter {
            guard let name = $0.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
            return !name.isEmpty
        }
    }

    private var totalLabel: String {
        let count = details.reaction.count
        return "\(count) \(count == 1 ? "person" : "people") reacted"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        Text(details.reaction.emoji)
                            .font(.system(size: 30))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(totalLabel)
                                .font(AppFont.subheadline(weight: .semibold))
                                .foregroundStyle(MessageDesign.primary(for: colorScheme))
                            if details.reaction.reactedByCurrentUser {
                                Text("You reacted")
                                    .font(AppFont.caption())
                                    .foregroundStyle(MessageDesign.muted(for: colorScheme))
                            }
                        }
                    }
                }

                if namedUsers.isEmpty {
                    Section {
                        Text("Names will appear here when the conversation refresh includes reaction details.")
                            .font(AppFont.subheadline())
                            .foregroundStyle(MessageDesign.muted(for: colorScheme))
                    }
                } else {
                    Section("Reactions") {
                        ForEach(namedUsers) { user in
                            Text(user.displayName ?? "Member")
                                .font(AppFont.subheadline())
                                .foregroundStyle(MessageDesign.primary(for: colorScheme))
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MessageDesign.background(for: colorScheme))
            .navigationTitle("Reactions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct MessageBubble: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsMessageActions = false
    @State private var showsEmojiPicker = false
    @State private var holdFeedbackTrigger = 0
    let message: KTPMessage
    let sender: MessageSender
    let isSentByCurrentUser: Bool
    let showsSenderIdentity: Bool
    let apiService: KTPAPIService
    let attachmentSourceID: String
    let attachmentData: Data?
    let loadAttachmentData: () async throws -> Data
    let replyTo: MessageReplyReference?
    let replyMessage: () -> Void
    let allowsReactions: Bool
    let reactions: [MessageReactionSummary]
    let updatingEmojis: Set<String>
    let toggleReaction: (String) -> Void
    let showReactionDetails: (MessageReactionSummary) -> Void
    let deleteMessage: (() -> Void)?
    let isDeleting: Bool
    let reportMessage: (() -> Void)?

    var body: some View {
        VStack(alignment: isSentByCurrentUser ? .trailing : .leading, spacing: 6) {
            messageHeader

            messageSurface
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.35, maximumDistance: 22)
                        .onEnded { _ in
                            holdFeedbackTrigger += 1
                            showsMessageActions = true
                        }
                )
                .sensoryFeedback(.impact(weight: .medium), trigger: holdFeedbackTrigger)
                .popover(
                    isPresented: $showsMessageActions,
                    attachmentAnchor: .rect(.bounds),
                    arrowEdge: isSentByCurrentUser ? .trailing : .leading
                ) {
                    messageActionsPopover
                        .presentationCompactAdaptation(.popover)
                }
                .sheet(isPresented: $showsEmojiPicker) {
                    CustomReactionPicker { emoji in
                        toggleReaction(emoji)
                    }
                    .presentationDetents([.medium])
                }

            if allowsReactions, !reactions.isEmpty {
                reactionBar
            }
        }
        .frame(maxWidth: .infinity, alignment: isSentByCurrentUser ? .trailing : .leading)
        .accessibilityHint(
            isSentByCurrentUser
                ? "Touch and hold for reactions and message options"
                : "Touch and hold for reactions and reporting options"
        )
    }

    private var messageSurface: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let replyTo {
                MessageReplyPreview(replyTo: replyTo)
            }

            if let attachment = message.attachment, attachment.isImage {
                MessageAttachmentPreview(
                    attachment: attachment,
                    sourceID: attachmentSourceID,
                    cachedData: attachmentData,
                    loadData: loadAttachmentData
                )
            }

            if !message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(message.body)
                    .font(.body)
                    .foregroundStyle(MessageDesign.primary(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let createdAt = message.createdAt {
                Text(createdAt.relativeMessageTime)
                    .font(AppFont.caption(weight: .medium))
                    .foregroundStyle(MessageDesign.muted(for: colorScheme))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: 320, alignment: .leading)
        .modifier(MessageBubbleSurface(
            isSentByCurrentUser: isSentByCurrentUser,
            colorScheme: colorScheme
        ))
    }

    private var messageActionsPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                showsMessageActions = false
                replyMessage()
            } label: {
                Label("Reply", systemImage: "arrowshape.turn.up.left")
                    .font(AppFont.footnote(weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .contentShape(Rectangle())
            }

            if allowsReactions {
                Divider()

                HStack(spacing: 4) {
                    ForEach(MessageReactionOptions.emojis, id: \.self) { emoji in
                        Button {
                            showsMessageActions = false
                            toggleReaction(emoji)
                        } label: {
                            Text(emoji)
                                .font(.system(size: 22))
                                .frame(width: 38, height: 38)
                                .background(
                                    hasCurrentUserReaction(emoji)
                                        ? MessageDesign.selectionTint(for: colorScheme)
                                        : Color.clear,
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(updatingEmojis.contains(emoji))
                        .accessibilityLabel(
                            hasCurrentUserReaction(emoji)
                                ? "Remove \(emoji) reaction"
                                : "React with \(emoji)"
                        )
                    }
                    Button {
                        showsMessageActions = false
                        showsEmojiPicker = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Choose another emoji reaction")
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }

            if let reportMessage {
                Divider()

                Button(role: .destructive) {
                    showsMessageActions = false
                    reportMessage()
                } label: {
                    Label("Report Message", systemImage: "exclamationmark.bubble")
                        .font(AppFont.footnote(weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }

            if let deleteMessage {
                Divider()

                Button(role: .destructive) {
                    showsMessageActions = false
                    deleteMessage()
                } label: {
                    Label(isDeleting ? "Deleting…" : "Delete Message", systemImage: "trash")
                        .font(AppFont.footnote(weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .disabled(isDeleting)
            }
        }
        .padding(12)
        .frame(width: 230)
    }

    private func hasCurrentUserReaction(_ emoji: String) -> Bool {
        reactions.contains { $0.emoji == emoji && $0.reactedByCurrentUser }
    }

    @ViewBuilder
    private var messageHeader: some View {
        if showsSenderIdentity {
            HStack(spacing: 6) {
                if isSentByCurrentUser {
                    senderName
                    senderAvatar
                } else {
                    senderAvatar
                    senderName
                }
            }
        }
    }

    private var senderName: some View {
        Text(sender.name)
            .font(AppFont.caption(weight: .bold))
            .foregroundStyle(MessageDesign.muted(for: colorScheme))
            .lineLimit(1)
    }

    private var senderAvatar: some View {
        AuthenticatedMessageAvatar(sender: sender, size: 30, apiService: apiService)
            .frame(width: 30, height: 30)
    }

    private var reactionBar: some View {
        HStack(spacing: 6) {
            ForEach(reactions) { reaction in
                Button {
                    showReactionDetails(reaction)
                } label: {
                    HStack(spacing: 4) {
                        Text(reaction.emoji)
                        Text("\(reaction.count)")
                            .font(AppFont.caption(weight: .semibold))
                    }
                    .foregroundStyle(MessageDesign.primary(for: colorScheme))
                    .padding(.horizontal, 9)
                    .frame(minHeight: 36)
                    .background(
                        reaction.reactedByCurrentUser
                            ? MessageDesign.selectionTint(for: colorScheme)
                            : MessageDesign.card(for: colorScheme),
                        in: Capsule()
                    )
                    .overlay {
                        Capsule()
                            .stroke(MessageDesign.border(for: colorScheme), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "\(reaction.emoji) reaction, \(reaction.count), "
                    + (reaction.reactedByCurrentUser ? "selected" : "not selected")
                )
                .accessibilityHint("Shows who reacted")
            }
        }
    }
}

struct MessageAttachmentPreview: View {
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var thumbnailRepository: MessageAttachmentThumbnailRepository
    let attachment: MessageAttachment
    let sourceID: String
    let cachedData: Data?
    let loadData: () async throws -> Data

    @State private var image: UIImage?
    @State private var gifData: Data?
    @State private var loadFailed = false

    var body: some View {
        Group {
            if attachment.isGIF, let gifData {
                AnimatedGIFView(data: gifData)
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if loadFailed {
                unavailableMedia
            } else {
                ProgressView()
                    .frame(width: 220, height: 152)
            }
        }
        .frame(width: 220, height: 152)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task(id: attachmentLoadID) {
            do {
                if attachment.isGIF {
                    if let cachedData {
                        gifData = cachedData
                    } else {
                        gifData = try await loadData()
                    }
                    // GIFs remain animated instead of being flattened into a
                    // thumbnail. They are not decoded by UIImage in the scroll path.
                    return
                }

                image = await thumbnailRepository.image(
                    for: sourceID,
                    pointSize: 220,
                    displayScale: displayScale,
                    loadData: {
                        if let cachedData { return cachedData }
                        return try await loadData()
                    }
                )
                loadFailed = image == nil
            } catch is CancellationError {
                return
            } catch {
                loadFailed = true
            }
        }
        .accessibilityLabel(attachment.isGIF ? "Animated GIF attachment" : "Image attachment")
    }

    private var attachmentLoadID: String {
        "\(sourceID)-\(attachment.filename ?? "attachment")-\(cachedData?.count ?? 0)-\(Int(displayScale * 220))"
    }

    private var unavailableMedia: some View {
        Label("Image unavailable", systemImage: "photo.badge.exclamationmark")
            .font(AppFont.footnote(weight: .semibold))
            .foregroundStyle(MessageDesign.muted(for: .light))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AnimatedGIFView: UIViewRepresentable {
    let data: Data

    final class Coordinator {
        var loadedContentHash: Int?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.backgroundColor = .clear
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // SwiftUI can call updateUIView while an unrelated row state changes.
        // Reloading a WebKit GIF restarts its animation and unnecessarily
        // decodes the asset, so only hand WebKit new content.
        let contentHash = data.hashValue
        guard context.coordinator.loadedContentHash != contentHash else { return }
        context.coordinator.loadedContentHash = contentHash
        webView.load(
            data,
            mimeType: "image/gif",
            characterEncodingName: "utf-8",
            baseURL: URL(string: "about:blank")!
        )
    }
}

struct MessageAttachmentDraftPreview: View {
    let attachment: MessageAttachmentUpload
    let previewImage: UIImage?
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if attachment.isGIF {
                AnimatedGIFView(data: attachment.data)
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            } else if let previewImage {
                Image(uiImage: previewImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            Spacer(minLength: 0)

            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 19, weight: .semibold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove attachment")
        }
        .padding(8)
        .background(MessageDesign.input(for: .light), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension MessageAttachment {
    var isImage: Bool {
        mimeType?.lowercased().hasPrefix("image/") == true || kind.lowercased() == "image"
    }

    var isGIF: Bool {
        mimeType?.lowercased() == "image/gif" || filename?.lowercased().hasSuffix(".gif") == true
    }
}

extension MessageAttachmentUpload {
    var isGIF: Bool {
        mimeType.lowercased() == "image/gif" || fileName.lowercased().hasSuffix(".gif")
    }
}

enum MessageAttachmentLimits {
    static let maximumBytes = 25 * 1024 * 1024
}

enum MessageAttachmentError: LocalizedError {
    case unreadableImage
    case unsupportedType
    case fileTooLarge

    var errorDescription: String? {
        switch self {
        case .unreadableImage:
            return "Couldn’t read that image or GIF."
        case .unsupportedType:
            return "Choose an image or GIF file."
        case .fileTooLarge:
            return "Images and GIFs must be 25 MB or smaller."
        }
    }
}

struct MessagePickedImage: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let fileExtension = received.file.pathExtension.isEmpty ? "jpg" : received.file.pathExtension
            let copiedURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(fileExtension)
            try FileManager.default.copyItem(at: received.file, to: copiedURL)
            return MessagePickedImage(url: copiedURL)
        }
    }
}
