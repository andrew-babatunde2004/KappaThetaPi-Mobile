import SwiftUI

struct MessageConversationView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var authManager: AuthManager
    @State private var messages: [KTPMessage] = []
    @State private var isLoading = false
    @State private var isRefreshingConversation = false
    @State private var loadError: String?
    @State private var sentMessageIDs: Set<String> = []
    @State private var renderWindow = ConversationRenderWindow()
    @State private var isAwayFromLatest = false
    @State private var scrollRequest: ConversationScrollRequest?
    @State private var reportTarget: ReportTarget?
    @State private var isBlocked = false
    @State private var isUpdatingBlock = false
    @State private var showsBlockConfirmation = false
    @State private var blockErrorMessage: String?
    @State private var reactionsByMessageID: [String: [String: MessageReactionSummary]] = [:]
    @State private var updatingReactionKeys: Set<String> = []
    @State private var reactionErrorMessage: String?
    @State private var reactionDetails: MessageReactionDetails?
    @State private var replyingTo: KTPMessage?
    @State private var messagePendingDeletion: KTPMessage?
    @State private var deletingMessageIDs: Set<String> = []
    @State private var deleteErrorMessage: String?
    @State private var attachmentDataByMessageID: [String: Data] = [:]
    @State private var groupDetailsChat: GroupChat?
    @State private var isConversationMuted = false
    @State private var isUpdatingMute = false
    @State private var muteErrorMessage: String?
    @State private var isShowingCachedMessages = false
    @State private var pendingDeliveryCount = 0
    private let offlineStore = MessageOfflineStore.shared
    /// Group-message payloads do not always include sender display metadata.
    /// Keep the existing group-member endpoint as the source of truth for the
    /// name and profile image shown beside those messages.
    @State private var groupMembersByID: [String: DirectoryMember] = [:]
    @State private var isComposerFocused = false

    let thread: MessageThread

    private var isPreview: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    private var apiService: KTPAPIService {
        KTPAPIService(accessTokenProvider: { [authManager] in
            try await authManager.validAccessToken()
        })
    }

    private var conversationBase: some View {
        VStack(spacing: 12) {
            if isShowingCachedMessages || pendingDeliveryCount > 0 {
                MessageOfflineBanner(message: offlineStatusMessage)
            }

            if isBlocked {
                MessagesStatusCard(message: "You blocked \(thread.displayName). Unblock them to resume this conversation.")
            } else if isLoading && messages.isEmpty {
                MessagesStatusCard(message: "Loading conversation...")
            } else if let loadError {
                ConversationLoadFailure(message: loadError) {
                    Task { await loadConversation(showsLoadingState: true) }
                }
            } else if messages.isEmpty {
                ConversationEmptyState(thread: thread)
            } else {
                messageTimeline
            }

        }
        // Fill the navigation destination so the safe-area composer is anchored to
        // the bottom of the screen instead of immediately following short content.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Clear every delivered alert for this thread, including older
            // notifications that were not the one the member tapped.
            await MessageNotificationCleaner.clearDeliveredNotifications(for: thread)
            await monitorConversation()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task {
                await MessageNotificationCleaner.clearDeliveredNotifications(for: thread)
                await flushPendingMessages()
                await loadConversation(showsLoadingState: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .messageThreadShouldRefresh)) { _ in
            Task { await loadConversation(showsLoadingState: false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .connectivityRestored)) { _ in
            Task {
                await flushPendingMessages()
                await loadConversation(showsLoadingState: false)
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                conversationTitleAvatar
            }

            if directConversation != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            Task { await setConversationMuted(!isConversationMuted) }
                        } label: {
                            Label(
                                isConversationMuted ? "Unmute Member" : "Mute Member",
                                systemImage: isConversationMuted ? "bell" : "bell.slash"
                            )
                        }

                        if isBlocked {
                            Button("Unblock Member") {
                                Task { await setBlocked(false) }
                            }
                        } else {
                            Button("Block Member", role: .destructive) {
                                showsBlockConfirmation = true
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .disabled(isUpdatingBlock || isUpdatingMute)
                    .accessibilityLabel("Conversation options")
                }
            } else if case .group(let chat) = thread {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            groupDetailsChat = chat
                        } label: {
                            Label("Group Details", systemImage: "person.3")
                        }

                        Button {
                            Task { await setConversationMuted(!isConversationMuted) }
                        } label: {
                            Label(
                                isConversationMuted ? "Unmute Group" : "Mute Group",
                                systemImage: isConversationMuted ? "bell" : "bell.slash"
                            )
                        }
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .disabled(isUpdatingMute)
                    .accessibilityLabel("Group options")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isBlocked {
                MessageComposerView(
                    replyTo: replyingTo.map(replyReference(for:)),
                    cancelReply: { replyingTo = nil },
                    send: { content, attachment, reply in
                        try await sendMessage(content: content, attachment: attachment, reply: reply)
                    },
                    focusChanged: handleComposerFocusChange
                )
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .background(MessageDesign.background(for: colorScheme))
            }
        }
        .background(MessageDesign.background(for: colorScheme).ignoresSafeArea())
    }

    var body: some View {
        conversationBase
        .sheet(item: $reportTarget) { target in
            ReportContentSheet(target: target)
        }
        .sheet(item: $groupDetailsChat) { chat in
            GroupChatDetailsView(chat: chat, apiService: apiService)
        }
        .sheet(item: $reactionDetails) { details in
            MessageReactionDetailsView(details: details)
        }
        .confirmationDialog(
            "Block \(thread.displayName)?",
            isPresented: $showsBlockConfirmation,
            titleVisibility: .visible
        ) {
            Button("Block Member", role: .destructive) {
                Task { await setBlocked(true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They will not be able to start new direct messages with you, and their messages will be hidden from your conversation and group-chat views.")
        }
        .alert("Couldn’t Update Block", isPresented: Binding(
            get: { blockErrorMessage != nil },
            set: { if !$0 { blockErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(blockErrorMessage ?? "Please try again.")
        }
        .alert("Couldn’t Update Mute", isPresented: Binding(
            get: { muteErrorMessage != nil },
            set: { if !$0 { muteErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(muteErrorMessage ?? "Please try again.")
        }
        .alert("Couldn’t Update Reaction", isPresented: Binding(
            get: { reactionErrorMessage != nil },
            set: { if !$0 { reactionErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(reactionErrorMessage ?? "Please try again.")
        }
        .overlay {
            if let message = messagePendingDeletion {
                MessageDeleteConfirmationOverlay(
                    cancel: {
                        withAnimation(.easeOut(duration: 0.16)) {
                            messagePendingDeletion = nil
                        }
                    },
                    confirm: {
                        messagePendingDeletion = nil
                        Task { await deleteMessage(message) }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
        .animation(.easeOut(duration: 0.16), value: messagePendingDeletion?.id)
        .alert("Couldn’t Delete Message", isPresented: Binding(
            get: { deleteErrorMessage != nil },
            set: { if !$0 { deleteErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteErrorMessage ?? "Please try again.")
        }
    }

    private var directConversation: MessageConversation? {
        guard case .direct(let conversation) = thread else { return nil }
        return conversation
    }

    private var accountID: String {
        authManager.currentUserID ?? "authenticated-user"
    }

    private func handleComposerFocusChange(_ isFocused: Bool) {
        isComposerFocused = isFocused
        guard isFocused, !messages.isEmpty else { return }

        // Let the keyboard finish resizing the timeline before aligning the
        // newest bubble. Scrolling during the transition can place content
        // underneath the composer.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard isComposerFocused else { return }
            scrollRequest = .latest(UUID())
        }
    }

    private var offlineStatusMessage: String {
        if pendingDeliveryCount == 1 {
            return "1 message waiting to send"
        }
        if pendingDeliveryCount > 1 {
            return "\(pendingDeliveryCount) messages waiting to send"
        }
        return "Showing saved messages"
    }

    @ViewBuilder
    private var conversationTitleAvatar: some View {
        switch thread {
        case .direct(let conversation):
            ProfileAvatarView(
                imageURL: conversation.profileImageURL,
                profileID: conversation.userId,
                name: conversation.displayName,
                isGroup: false,
                size: 34,
                apiService: apiService
            )
        case .group(let chat):
            GroupChatAvatar(chat: chat, size: 34, apiService: apiService)
        }
    }

    private var visibleMessages: [KTPMessage] {
        Array(messages.suffix(renderWindow.visibleCount))
    }

    private var messageTimeline: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                ScrollView(showsIndicators: false) {
                    messageStack
                }
                // The timeline is inserted only after the initial API load, so
                // an earlier scroll request can predate the ScrollViewReader.
                // Giving the scroll view a bottom default guarantees that a
                // newly opened thread begins at its most recent message.
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .onScrollGeometryChange(for: Bool.self, of: { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - 32
                }, action: { _, isAwayFromLatest in
                    self.isAwayFromLatest = isAwayFromLatest
                })

                if isAwayFromLatest {
                    Button("Jump to Latest", systemImage: "arrow.down") {
                        scrollRequest = .latest(UUID())
                    }
                    .modifier(MessageTimelineActionSurface(prominent: true))
                    .padding(12)
                }
            }
            .onChange(of: scrollRequest) { _, request in
                guard let request else { return }

                Task { @MainActor in
                    await Task.yield()

                    switch request {
                    case .preservePosition(let messageID):
                        proxy.scrollTo(messageID, anchor: .top)
                    case .latest:
                        if let latestMessageID = visibleMessages.last?.id {
                            withAnimation {
                                proxy.scrollTo(latestMessageID, anchor: .bottom)
                            }
                        }
                    }
                }
            }
            .onAppear {
                // The initial request is set while the loading state is still
                // displayed, before this reader exists. Scroll explicitly once
                // the timeline has been laid out so opening a conversation always
                // lands on its newest message.
                Task { @MainActor in
                    await Task.yield()
                    if let latestMessageID = visibleMessages.last?.id {
                        proxy.scrollTo(latestMessageID, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var messageStack: some View {
        messageStackContent
    }

    private var messageStackContent: some View {
        LazyVStack(spacing: 10) {
            if renderWindow.hasEarlierMessages(totalCount: messages.count) {
                Button("Load earlier messages") {
                    let preservedMessageID = visibleMessages.first?.id
                    renderWindow.loadEarlierMessages(totalCount: messages.count)

                    if let preservedMessageID {
                        scrollRequest = .preservePosition(preservedMessageID)
                    }
                }
                .modifier(MessageTimelineActionSurface(prominent: false))
                .padding(.bottom, 4)
            }

            ForEach(visibleMessages) { message in
                MessageBubble(
                    message: message,
                    sender: sender(for: message),
                    isSentByCurrentUser: isSentByCurrentUser(message),
                    showsSenderIdentity: startsMessageGroup(for: message),
                    apiService: apiService,
                    attachmentSourceID: "\(thread.id)-\(message.id)",
                    attachmentData: attachmentDataByMessageID[message.id],
                    loadAttachmentData: { try await attachmentData(for: message) },
                    replyTo: resolvedReply(for: message),
                    replyMessage: { beginReply(to: message) },
                    allowsReactions: true,
                    reactions: reactionSummaries(for: message),
                    updatingEmojis: updatingEmojis(for: message),
                    toggleReaction: { emoji in
                        Task { await toggleReaction(emoji, on: message) }
                    },
                    showReactionDetails: { reaction in
                        reactionDetails = MessageReactionDetails(messageID: message.id, reaction: reaction)
                    },
                    deleteMessage: isSentByCurrentUser(message) && !message.id.hasPrefix("local-") ? {
                        messagePendingDeletion = message
                    } : nil,
                    isDeleting: deletingMessageIDs.contains(message.id),
                    reportMessage: isSentByCurrentUser(message) ? nil : {
                        reportTarget = ReportTarget.message(
                            message,
                            isGroupMessage: thread.isGroup,
                            senderName: sender(for: message).name
                        )
                    }
                )
            }

        }
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func startsMessageGroup(for message: KTPMessage) -> Bool {
        guard let messageIndex = messages.firstIndex(where: { $0.id == message.id }) else {
            return true
        }

        // A visible window can begin in the middle of a run. Show its sender so
        // the truncated timeline still has useful context.
        guard message.id != visibleMessages.first?.id, messageIndex > 0 else {
            return true
        }

        let previousMessage = messages[messageIndex - 1]
        guard isSameMessageSender(previousMessage, message) else {
            return true
        }

        guard let previousDate = previousMessage.createdAt,
              let messageDate = message.createdAt else {
            return false
        }

        return messageDate.timeIntervalSince(previousDate) > MessageGrouping.maximumInterval
    }

    private func isSameMessageSender(_ left: KTPMessage, _ right: KTPMessage) -> Bool {
        let leftIsCurrentUser = isSentByCurrentUser(left)
        guard leftIsCurrentUser == isSentByCurrentUser(right) else { return false }
        guard !leftIsCurrentUser else { return true }

        if let leftSenderID = left.senderId, let rightSenderID = right.senderId {
            return leftSenderID == rightSenderID
        }

        return sender(for: left).name.caseInsensitiveCompare(sender(for: right).name) == .orderedSame
    }

    private func sender(for message: KTPMessage) -> MessageSender {
        switch thread {
        case .direct(let conversation):
            if message.senderId == conversation.userId {
                return MessageSender(
                    id: conversation.userId,
                    name: conversation.displayName,
                    imageURL: message.senderProfileImageURL ?? conversation.profileImageURL
                )
            }

            return MessageSender(
                id: message.senderId,
                name: message.senderDisplayName ?? "You",
                imageURL: message.senderProfileImageURL
            )
        case .group:
            if let senderID = message.senderId,
               let member = groupMembersByID[senderID] {
                return MessageSender(
                    id: member.authentikID ?? member.id,
                    name: member.name,
                    imageURL: message.senderProfileImageURL
                )
            }

            if isSentByCurrentUser(message), let currentUser = authManager.currentUserProfile {
                return MessageSender(
                    id: currentUser.id,
                    name: currentUser.displayName,
                    imageURL: message.senderProfileImageURL
                )
            }

            return MessageSender(
                id: message.senderId,
                name: message.senderDisplayName ?? "Member",
                imageURL: message.senderProfileImageURL
            )
        }
    }

    private func replyReference(for message: KTPMessage) -> MessageReplyReference {
        MessageReplyReference(
            id: message.id,
            senderID: message.senderId,
            senderDisplayName: sender(for: message).name,
            body: message.body,
            attachment: message.attachment
        )
    }

    private func resolvedReply(for message: KTPMessage) -> MessageReplyReference? {
        guard let reply = message.replyTo else { return nil }

        // Some API versions send only `reply_to_id`. Fill in that preview from
        // the loaded timeline whenever the original message is still available.
        if reply.body?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false,
           reply.attachment == nil,
           let original = messages.first(where: { $0.id == reply.id }) {
            return replyReference(for: original)
        }

        return reply
    }

    private func beginReply(to message: KTPMessage) {
        replyingTo = message
        isComposerFocused = true
    }

    private func preservingReply(
        _ reply: MessageReplyReference?,
        on message: KTPMessage
    ) -> KTPMessage {
        guard message.replyTo == nil, let reply else { return message }
        return KTPMessage(
            id: message.id,
            senderId: message.senderId,
            recipientId: message.recipientId,
            senderDisplayName: message.senderDisplayName,
            senderProfileImageURL: message.senderProfileImageURL,
            body: message.body,
            attachment: message.attachment,
            createdAt: message.createdAt,
            isRead: message.isRead,
            isDeleted: message.isDeleted,
            replyTo: reply,
            reactions: message.reactions
        )
    }

    private func isSentByCurrentUser(_ message: KTPMessage) -> Bool {
        if sentMessageIDs.contains(message.id) {
            return true
        }

        switch thread {
        case .direct(let conversation):
            if message.senderId == authManager.currentUserID {
                return true
            }

            if message.recipientId == authManager.currentUserID {
                return false
            }

            if message.senderId == conversation.userId {
                return false
            }

            if message.recipientId == conversation.userId {
                return true
            }

            return false
        case .group:
            return message.senderId == authManager.currentUserID ||
                message.senderDisplayName?.caseInsensitiveCompare("You") == .orderedSame
        }
    }

    @MainActor
    private func loadBlockState() async {
        guard let conversation = directConversation else { return }

        do {
            isBlocked = try await apiService.fetchBlockedUserIDs().contains(conversation.userId)
        } catch is CancellationError {
            return
        } catch {
            blockErrorMessage = "Could not load this member’s block status."
        }
    }

    @MainActor
    private func setBlocked(_ shouldBlock: Bool) async {
        guard let conversation = directConversation, !isUpdatingBlock else { return }
        isUpdatingBlock = true
        blockErrorMessage = nil

        do {
            if shouldBlock {
                try await apiService.blockUser(id: conversation.userId)
                messages = []
                isComposerFocused = false
            } else {
                try await apiService.unblockUser(id: conversation.userId)
            }
            isBlocked = shouldBlock

            if !shouldBlock {
                await loadConversation()
            }
        } catch {
            blockErrorMessage = shouldBlock
                ? "Could not block this member. Please try again."
                : "Could not unblock this member. Please try again."
        }

        isUpdatingBlock = false
    }

    @MainActor
    private func loadMuteState() async {
        switch thread {
        case .direct(let conversation):
            isConversationMuted = DirectMessageMutePreferences.isMuted(conversation.userId)
        case .group(let chat):
            isConversationMuted = GroupChatMutePreferences.isMuted(chat.id)
        }

        do {
            let preferences = try await apiService.fetchMessageMutePreferences()
            preferences.cacheLocally()
            switch thread {
            case .direct(let conversation):
                isConversationMuted = preferences.directUserIDs.contains(conversation.userId)
            case .group(let chat):
                isConversationMuted = preferences.groupChatIDs.contains(chat.id)
            }
        } catch is CancellationError {
            return
        } catch {
            // The local preference remains usable while offline.
        }
    }

    @MainActor
    private func setConversationMuted(_ shouldMute: Bool) async {
        guard !isUpdatingMute else { return }
        isUpdatingMute = true
        muteErrorMessage = nil

        do {
            switch thread {
            case .direct(let conversation):
                let muted = try await apiService.setDirectMessageMuted(shouldMute, userID: conversation.userId)
                isConversationMuted = muted
                DirectMessageMutePreferences.setMuted(muted, for: conversation.userId)
            case .group(let chat):
                let muted = try await apiService.setGroupChatMuted(shouldMute, chatID: chat.id)
                isConversationMuted = muted
                GroupChatMutePreferences.setMuted(muted, for: chat.id)
            }
        } catch is CancellationError {
            isUpdatingMute = false
            return
        } catch {
            muteErrorMessage = "Could not update notification settings for this conversation. Please try again."
        }

        isUpdatingMute = false
    }

    @MainActor
    private func monitorConversation() async {
        await hydrateConversationCache()
        await loadBlockState()
        await loadMuteState()
        // Sender metadata should not delay the first history request.
        Task { await loadGroupMembers() }
        await flushPendingMessages()
        await loadConversation(showsLoadingState: true)

        while !Task.isCancelled {
            do {
                // Match the website's 5–10 second foreground polling window.
                try await Task.sleep(nanoseconds: 8_000_000_000)
            } catch {
                return
            }

            guard scenePhase == .active, !isBlocked else { continue }
            await loadConversation(showsLoadingState: false)
        }
    }

    /// Resolves group-message sender IDs to the same member identities used by
    /// direct conversations. A failure here must not prevent the message
    /// timeline from loading; the message payload remains the fallback.
    @MainActor
    private func loadGroupMembers() async {
        guard case .group(let chat) = thread else { return }

        do {
            let members = try await apiService.fetchGroupChatMembers(chatID: chat.id)
            var membersByID: [String: DirectoryMember] = [:]
            for member in members {
                membersByID[member.id] = member
                if let authentikID = member.authentikID, !authentikID.isEmpty {
                    membersByID[authentikID] = member
                }
            }
            groupMembersByID = membersByID
        } catch is CancellationError {
            return
        } catch {
            return
        }
    }

    @MainActor
    private func loadConversation(showsLoadingState: Bool = true) async {
#if DEBUG
        if isPreview {
            messages = KTPMessage.previewSamples
            seedReactionState(from: messages)
            renderWindow.reset(totalCount: messages.count)
            scrollRequest = .latest(UUID())
            loadError = nil
            return
        }
#endif

        guard !isRefreshingConversation else { return }
        isRefreshingConversation = true
        defer { isRefreshingConversation = false }

        if showsLoadingState {
            isLoading = true
            loadError = nil
        }

        do {
            // The documented API returns complete histories for both direct and
            // group conversations. Poll that stable contract rather than relying
            // on optional cursor/ETag extensions that can leave a newly opened
            // conversation without rendered content.
            let loadedMessages: [KTPMessage]
            switch thread {
            case .direct(let conversation):
                loadedMessages = try await apiService.fetchConversation(with: conversation.userId)
            case .group(let chat):
                loadedMessages = try await apiService.fetchGroupChatMessages(chatId: chat.id)
            }

            let existingMessageIDs = Set(messages.map(\.id))
            let pendingDeliveries = await offlineStore.pendingDeliveries(
                accountID: accountID,
                threadID: thread.id
            )
            let pendingMessages = pendingDeliveries.map { $0.localMessage(currentUserID: authManager.currentUserID) }
            sentMessageIDs.formUnion(pendingMessages.map(\.id))
            pendingDeliveryCount = pendingDeliveries.count
            let resolvedMessages = (loadedMessages + pendingMessages)
                .filter { !$0.isDeleted }
                .sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
            let hasNewMessages = !Set(resolvedMessages.map(\.id))
                .subtracting(existingMessageIDs)
                .isEmpty

            if resolvedMessages != messages {
                messages = resolvedMessages
                updateReactionState(
                    for: resolvedMessages,
                    removing: [],
                    replacesAll: true
                )
                renderWindow.reset(totalCount: resolvedMessages.count)
            }
            await offlineStore.saveConversation(messages, threadID: thread.id, accountID: accountID)
            isShowingCachedMessages = false

            if showsLoadingState || (hasNewMessages && !isAwayFromLatest) {
                scrollRequest = .latest(UUID())
            }

            if showsLoadingState || hasNewMessages {
                switch thread {
                case .direct(let conversation):
                    try? await apiService.markConversationRead(with: conversation.userId)
                case .group(let chat):
                    try? await apiService.markGroupChatRead(chatId: chat.id)
                }
                NotificationCenter.default.post(name: .messageUnreadCountShouldRefresh, object: nil)
            }
        } catch is CancellationError {
            if showsLoadingState {
                isLoading = false
            }
            return
        } catch {
            if showsLoadingState, messages.isEmpty {
                loadError = messagesErrorMessage(for: error)
            } else if !messages.isEmpty {
                isShowingCachedMessages = true
            }
        }

        if showsLoadingState {
            isLoading = false
        }
    }

    @MainActor
    private func hydrateConversationCache() async {
        let cachedMessages = await offlineStore.loadConversation(threadID: thread.id, accountID: accountID)
        let pendingDeliveries = await offlineStore.pendingDeliveries(
            accountID: accountID,
            threadID: thread.id
        )
        let pendingMessages = pendingDeliveries.map { $0.localMessage(currentUserID: authManager.currentUserID) }
        let pendingIDs = Set(pendingMessages.map(\.id))
        let combined = cachedMessages.filter { !pendingIDs.contains($0.id) } + pendingMessages
        guard !combined.isEmpty else { return }

        messages = combined.sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
        sentMessageIDs.formUnion(pendingIDs)
        pendingDeliveryCount = pendingDeliveries.count
        seedReactionState(from: messages)
        renderWindow.reset(totalCount: messages.count)
        scrollRequest = .latest(UUID())
        isLoading = false
        isShowingCachedMessages = true
        for delivery in pendingDeliveries {
            if let attachment = delivery.attachment {
                attachmentDataByMessageID["pending-\(delivery.id)"] = attachment.data
            }
        }
    }

    @MainActor
    private func flushPendingMessages() async {
        guard ConnectivityMonitor.shared.isConnected else { return }
        let deliveries = await offlineStore.claimPendingDeliveries(accountID: accountID, threadID: thread.id)
        pendingDeliveryCount = deliveries.count

        for delivery in deliveries {
            do {
                let sentMessage: KTPMessage
                switch delivery.destination {
                case .direct:
                    sentMessage = try await apiService.sendMessage(
                        to: delivery.destinationID,
                        body: delivery.body,
                        attachment: delivery.attachment,
                        replyToMessageID: delivery.replyTo?.id
                    )
                case .group:
                    sentMessage = try await apiService.sendGroupChatMessage(
                        chatId: delivery.destinationID,
                        body: delivery.body,
                        attachment: delivery.attachment,
                        replyToMessageID: delivery.replyTo?.id
                    )
                }

                let pendingID = "pending-\(delivery.id)"
                messages.removeAll { $0.id == pendingID }
                sentMessageIDs.remove(pendingID)
                let resolvedSentMessage = preservingReply(delivery.replyTo, on: sentMessage)
                messages.append(resolvedSentMessage)
                sentMessageIDs.insert(resolvedSentMessage.id)
                if let attachment = delivery.attachment {
                    attachmentDataByMessageID[resolvedSentMessage.id] = attachment.data
                }
                attachmentDataByMessageID[pendingID] = nil
                await offlineStore.removeDelivery(id: delivery.id, accountID: accountID)
                pendingDeliveryCount -= 1
            } catch is CancellationError {
                await offlineStore.releaseDeliveries(ids: deliveries.map(\.id))
                return
            } catch {
                await offlineStore.releaseDeliveries(ids: [delivery.id])
                if isOfflineTransportError(error) {
                    await offlineStore.releaseDeliveries(ids: deliveries.map(\.id))
                    break
                }
            }
        }

        messages.sort { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
        renderWindow.reset(totalCount: messages.count)
        await offlineStore.saveConversation(messages, threadID: thread.id, accountID: accountID)
        if deliveries.count > pendingDeliveryCount {
            NotificationCenter.default.post(name: .messageThreadShouldRefresh, object: nil)
        }
    }

    private func merge(
        _ page: ConversationMessagePage,
        incrementally: Bool
    ) -> ConversationMessageMerge {
        let incomingMessages = page.messages.filter { !$0.isDeleted }
        let deletedMessageIDs = page.deletedMessageIDs.union(
            page.messages.lazy.filter(\.isDeleted).map(\.id)
        )

        // Cursor responses are normally ordered, append-only deltas. Keep that
        // inexpensive path free of a dictionary rebuild and full sort.
        if incrementally,
           deletedMessageIDs.isEmpty,
           isAppendOnlyDelta(incomingMessages) {
            return ConversationMessageMerge(
                messages: messages + incomingMessages,
                updatedMessages: incomingMessages,
                newMessageIDs: Set(incomingMessages.map(\.id)),
                deletedMessageIDs: []
            )
        }

        var mergedMessages = incrementally ? messages : []
        var indexesByID = Dictionary(uniqueKeysWithValues: mergedMessages.enumerated().map { ($1.id, $0) })
        var didChange = !incrementally
        var newMessageIDs = Set<String>()

        if !deletedMessageIDs.isEmpty {
            let retainedMessages = mergedMessages.filter { !deletedMessageIDs.contains($0.id) }
            didChange = didChange || retainedMessages.count != mergedMessages.count
            mergedMessages = retainedMessages
            indexesByID = Dictionary(uniqueKeysWithValues: mergedMessages.enumerated().map { ($1.id, $0) })
        }

        for message in incomingMessages {
            if let index = indexesByID[message.id] {
                if mergedMessages[index] != message {
                    mergedMessages[index] = message
                    didChange = true
                }
            } else {
                indexesByID[message.id] = mergedMessages.count
                mergedMessages.append(message)
                newMessageIDs.insert(message.id)
                didChange = true
            }
        }

        guard didChange else {
            return ConversationMessageMerge(
                messages: messages,
                updatedMessages: [],
                newMessageIDs: [],
                deletedMessageIDs: []
            )
        }

        if !isChronologicallyOrdered(mergedMessages) {
            mergedMessages.sort {
                ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
            }
        }

        return ConversationMessageMerge(
            messages: mergedMessages,
            updatedMessages: incomingMessages,
            newMessageIDs: newMessageIDs,
            deletedMessageIDs: deletedMessageIDs
        )
    }

    private func isAppendOnlyDelta(_ incomingMessages: [KTPMessage]) -> Bool {
        guard !incomingMessages.isEmpty else { return true }
        guard isChronologicallyOrdered(incomingMessages) else { return false }
        guard let latestMessage = messages.last else { return true }

        return (incomingMessages.first?.createdAt ?? .distantPast)
            >= (latestMessage.createdAt ?? .distantPast)
    }

    private func isChronologicallyOrdered(_ messages: [KTPMessage]) -> Bool {
        zip(messages, messages.dropFirst()).allSatisfy {
            ($0.createdAt ?? .distantPast) <= ($1.createdAt ?? .distantPast)
        }
    }

    private func updateReactionState(
        for updatedMessages: [KTPMessage],
        removing deletedMessageIDs: Set<String>,
        replacesAll: Bool
    ) {
        if replacesAll {
            seedReactionState(from: messages)
            return
        }

        for messageID in deletedMessageIDs {
            reactionsByMessageID[messageID] = nil
        }

        for message in updatedMessages {
            reactionsByMessageID[message.id] = Dictionary(
                uniqueKeysWithValues: message.reactions.map { ($0.emoji, $0) }
            )
        }
    }

    @MainActor
    private func sendMessage(
        content: String,
        attachment: MessageAttachmentUpload?,
        reply: MessageReplyReference?
    ) async throws {
        do {
            let sentMessage: KTPMessage
            switch thread {
            case .direct(let conversation):
                sentMessage = try await apiService.sendMessage(
                    to: conversation.userId,
                    body: content.isEmpty ? nil : content,
                    attachment: attachment,
                    replyToMessageID: reply?.id
                )
            case .group(let chat):
                sentMessage = try await apiService.sendGroupChatMessage(
                    chatId: chat.id,
                    body: content.isEmpty ? nil : content,
                    attachment: attachment,
                    replyToMessageID: reply?.id
                )
            }
            let resolvedSentMessage = preservingReply(reply, on: sentMessage)
            if let attachment {
                attachmentDataByMessageID[resolvedSentMessage.id] = attachment.data
            }
            messages.append(resolvedSentMessage)
            messages.sort { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
            sentMessageIDs.insert(resolvedSentMessage.id)
            renderWindow.reset(totalCount: messages.count)
            scrollRequest = .latest(UUID())
            replyingTo = nil
            loadError = nil
            await offlineStore.saveConversation(messages, threadID: thread.id, accountID: accountID)
            NotificationCenter.default.post(name: .messageThreadShouldRefresh, object: nil)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if isOfflineTransportError(error) || !ConnectivityMonitor.shared.isConnected {
                let destination: MessageOfflineStore.PendingDelivery.Destination
                let destinationID: String
                switch thread {
                case .direct(let conversation):
                    destination = .direct
                    destinationID = conversation.userId
                case .group(let chat):
                    destination = .group
                    destinationID = chat.id
                }
                let delivery = await offlineStore.enqueue(
                    destination: destination,
                    destinationID: destinationID,
                    body: content.isEmpty ? nil : content,
                    attachment: attachment,
                    replyTo: reply,
                    accountID: accountID
                )
                let pendingMessage = delivery.localMessage(currentUserID: authManager.currentUserID)
                messages.append(pendingMessage)
                sentMessageIDs.insert(pendingMessage.id)
                pendingDeliveryCount += 1
                if let attachment {
                    attachmentDataByMessageID[pendingMessage.id] = attachment.data
                }
                renderWindow.reset(totalCount: messages.count)
                scrollRequest = .latest(UUID())
                replyingTo = nil
                loadError = nil
                isShowingCachedMessages = true
                await offlineStore.saveConversation(messages, threadID: thread.id, accountID: accountID)
                NotificationCenter.default.post(name: .messageThreadShouldRefresh, object: nil)
            } else {
                throw error
            }
        }
    }

    private func attachmentData(for message: KTPMessage) async throws -> Data {
        switch thread {
        case .direct:
            return try await apiService.fetchMessageAttachmentData(messageID: message.id)
        case .group(let chat):
            return try await apiService.fetchGroupChatMessageAttachmentData(chatID: chat.id, messageID: message.id)
        }
    }

    private func reactionSummaries(for message: KTPMessage) -> [MessageReactionSummary] {
        Array(reactionsByMessageID[message.id, default: [:]].values)
            .filter { $0.count > 0 }
            .sorted { left, right in
                let leftIndex = MessageReactionOptions.emojis.firstIndex(of: left.emoji) ?? .max
                let rightIndex = MessageReactionOptions.emojis.firstIndex(of: right.emoji) ?? .max
                return leftIndex == rightIndex ? left.emoji < right.emoji : leftIndex < rightIndex
            }
    }

    private func updatingEmojis(for message: KTPMessage) -> Set<String> {
        Set((MessageReactionOptions.emojis + message.reactions.map(\.emoji)).filter {
            updatingReactionKeys.contains(reactionKey(messageID: message.id, emoji: $0))
        })
    }

    private func seedReactionState(from messages: [KTPMessage]) {
        reactionsByMessageID = Dictionary(uniqueKeysWithValues: messages.map { message in
            (
                message.id,
                Dictionary(uniqueKeysWithValues: message.reactions.map { ($0.emoji, $0) })
            )
        })
    }

    @MainActor
    private func toggleReaction(_ emoji: String, on message: KTPMessage) async {
        let updateKey = reactionKey(messageID: message.id, emoji: emoji)
        guard updatingReactionKeys.insert(updateKey).inserted else { return }
        defer { updatingReactionKeys.remove(updateKey) }

        let previous = reactionsByMessageID[message.id]?[emoji]
            ?? MessageReactionSummary(emoji: emoji, count: 0, reactedByCurrentUser: false)
        let isAdding = !previous.reactedByCurrentUser
        var updatedUsers = previous.users
        if let currentUserID = authManager.currentUserID {
            updatedUsers.removeAll { $0.id == currentUserID }
            if isAdding {
                updatedUsers.append(
                    MessageReactionUser(
                        id: currentUserID,
                        displayName: authManager.currentUserProfile?.displayName ?? "You"
                    )
                )
            }
        }
        let updated = MessageReactionSummary(
            emoji: emoji,
            count: max(0, previous.count + (isAdding ? 1 : -1)),
            reactedByCurrentUser: isAdding,
            users: updatedUsers
        )
        setReaction(updated, on: message.id)

        do {
            let serverReactions: [MessageReactionSummary]
            switch thread {
            case .direct:
                serverReactions = try await apiService.toggleMessageReaction(messageId: message.id, emoji: emoji)
            case .group(let chat):
                serverReactions = try await apiService.toggleGroupChatMessageReaction(
                    chatId: chat.id,
                    messageId: message.id,
                    emoji: emoji
                )
            }
            reactionsByMessageID[message.id] = Dictionary(
                uniqueKeysWithValues: serverReactions.map { ($0.emoji, $0) }
            )
        } catch is CancellationError {
            setReaction(previous, on: message.id)
        } catch {
            setReaction(previous, on: message.id)
            reactionErrorMessage = "The reaction could not be saved. Please try again."
        }
    }

    private func setReaction(_ reaction: MessageReactionSummary, on messageID: String) {
        if reaction.count == 0 {
            reactionsByMessageID[messageID]?[reaction.emoji] = nil
        } else {
            reactionsByMessageID[messageID, default: [:]][reaction.emoji] = reaction
        }
    }

    private func reactionKey(messageID: String, emoji: String) -> String {
        "\(messageID)|\(emoji)"
    }

    @MainActor
    private func deleteMessage(_ message: KTPMessage) async {
        guard deletingMessageIDs.insert(message.id).inserted else { return }
        messagePendingDeletion = nil
        deleteErrorMessage = nil
        defer { deletingMessageIDs.remove(message.id) }

        do {
            switch thread {
            case .direct:
                try await apiService.deleteMessage(id: message.id)
            case .group(let chat):
                try await apiService.deleteGroupChatMessage(chatId: chat.id, messageId: message.id)
            }

            messages.removeAll { $0.id == message.id }
            sentMessageIDs.remove(message.id)
            reactionsByMessageID[message.id] = nil
            renderWindow.reset(totalCount: messages.count)
            await offlineStore.saveConversation(messages, threadID: thread.id, accountID: accountID)
            NotificationCenter.default.post(name: .messageThreadShouldRefresh, object: nil)
        } catch is CancellationError {
            return
        } catch {
            deleteErrorMessage = "The message could not be deleted. Please try again."
        }
    }
}
