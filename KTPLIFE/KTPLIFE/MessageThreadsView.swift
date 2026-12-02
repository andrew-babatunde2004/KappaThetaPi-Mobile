import SwiftUI

import CoreTransferable
import PhotosUI
import UniformTypeIdentifiers
import WebKit

struct MessageThreadsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var authManager: AuthManager
    @State private var threads: [MessageThread] = []
    @State private var isLoading = true
    @State private var isRefreshing = false
    @State private var loadError: String?
    @State private var isShowingCachedThreads = false
    @State private var mutedDirectUserIDs: Set<String> = []
    @State private var mutedGroupChatIDs: Set<String> = []

    private let offlineStore = MessageOfflineStore.shared

    let refreshVersion: Int

    init(refreshVersion: Int = 0) {
        self.refreshVersion = refreshVersion
    }

    private var isPreview: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    private var apiService: KTPAPIService {
        KTPAPIService(accessTokenProvider: { [authManager] in
            try await authManager.validAccessToken()
        })
    }

    var body: some View {
        Group {
            if isLoading {
                MessagesStatusCard(message: "Loading messages...")
            } else if let loadError {
                MessagesStatusCard(message: loadError)
            } else if threads.isEmpty {
                MessagesStatusCard(message: "No conversations yet.")
            } else {
                VStack(alignment: .leading, spacing: MessageThreadLayout.sectionSpacing) {
                    if isShowingCachedThreads {
                        MessageOfflineBanner(message: "Showing saved conversations")
                    }

                    if !directThreads.isEmpty {
                        MessageThreadSection(
                            title: nil,
                            threads: directThreads,
                            mutedDirectUserIDs: mutedDirectUserIDs,
                            mutedGroupChatIDs: mutedGroupChatIDs,
                            apiService: apiService
                        )
                    }

                    if !groupThreads.isEmpty {
                        MessageThreadSection(
                            title: "Group Chats",
                            threads: groupThreads,
                            mutedDirectUserIDs: mutedDirectUserIDs,
                            mutedGroupChatIDs: mutedGroupChatIDs,
                            apiService: apiService
                        )
                    }
                }
            }
        }
        .task(id: refreshVersion) {
            await monitorConversations()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task {
                await loadMutePreferences()
                await loadConversations(showsLoadingState: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .messageThreadShouldRefresh)) { _ in
            Task { await loadConversations(showsLoadingState: false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .connectivityRestored)) { _ in
            Task {
                await flushPendingMessages()
                await loadConversations(showsLoadingState: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .messageMutePreferencesDidChange)) { _ in
            applyCachedMutePreferences()
        }
    }

    private var directThreads: [MessageThread] {
        threads.filter { !$0.isGroup }
    }

    private var groupThreads: [MessageThread] {
        threads.filter(\.isGroup)
    }

    @MainActor
    private func monitorConversations() async {
        applyCachedMutePreferences()
        await hydrateInboxCache()
        await loadMutePreferences()
        await flushPendingMessages()
        await loadConversations(showsLoadingState: true)

        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 8_000_000_000)
            } catch {
                return
            }

            await loadConversations(showsLoadingState: false)
        }
    }

    @MainActor
    private func loadMutePreferences() async {
        do {
            let preferences = try await apiService.fetchMessageMutePreferences()
            preferences.cacheLocally()
            mutedDirectUserIDs = Set(preferences.directUserIDs)
            mutedGroupChatIDs = Set(preferences.groupChatIDs)
        } catch is CancellationError {
            return
        } catch {
            // Keep the last-known choices when the preference endpoint is offline.
        }
    }

    @MainActor
    private func applyCachedMutePreferences() {
        mutedDirectUserIDs = DirectMessageMutePreferences.mutedUserIDs
        mutedGroupChatIDs = GroupChatMutePreferences.mutedChatIDs
    }

    @MainActor
    private func loadConversations(showsLoadingState: Bool) async {
#if DEBUG
        if isPreview {
            threads = MessageConversation.previewSamples.map(MessageThread.direct) + GroupChat.previewSamples.map(MessageThread.group)
            loadError = nil
            return
        }
#endif

        guard !isRefreshing else { return }
        isRefreshing = true
        if showsLoadingState, threads.isEmpty {
            isLoading = true
        }
        loadError = nil

        async let directResult = fetchDirectConversationsResult()
        async let groupResult = fetchGroupChatsResult()
        let (loadedDirectResult, loadedGroupResult) = await (directResult, groupResult)

        guard !Task.isCancelled else {
            isLoading = false
            isRefreshing = false
            return
        }

        let previousDirectThreads = directThreads
        let previousGroupThreads = groupThreads
        let resolvedDirectThreads: [MessageThread]
        let resolvedGroupThreads: [MessageThread]
        var loadFailures: [Error] = []
        var loadedFromNetwork = false

        switch loadedDirectResult {
        case .success(let conversations):
            resolvedDirectThreads = conversations.map(MessageThread.direct)
            loadedFromNetwork = true
        case .failure(let error):
            resolvedDirectThreads = previousDirectThreads
            loadFailures.append(error)
        }

        switch loadedGroupResult {
        case .success(let chats):
            resolvedGroupThreads = chats.map(MessageThread.group)
            loadedFromNetwork = true
        case .failure(let error):
            resolvedGroupThreads = previousGroupThreads
            loadFailures.append(error)
        }

        threads = sortedThreads(resolvedDirectThreads + resolvedGroupThreads)
        isShowingCachedThreads = !loadFailures.isEmpty && !threads.isEmpty
        if loadedFromNetwork {
            await offlineStore.saveInbox(threads, accountID: accountID)
        }

        // A group-chat outage should not erase working direct messages (or vice
        // versa). Only replace the inbox with an error when neither request
        // succeeded and there is no previously loaded content to preserve.
        if loadFailures.count == 2, threads.isEmpty, let error = loadFailures.first {
            loadError = messagesErrorMessage(for: error)
        }

        isLoading = false
        isRefreshing = false
    }

    @MainActor
    private func hydrateInboxCache() async {
        let cachedThreads = await offlineStore.loadInbox(accountID: accountID)
        guard threads.isEmpty, !cachedThreads.isEmpty else { return }
        threads = sortedThreads(cachedThreads)
        isLoading = false
        isShowingCachedThreads = true
    }

    @MainActor
    private func flushPendingMessages() async {
        guard ConnectivityMonitor.shared.isConnected else { return }
        let deliveries = await offlineStore.claimPendingDeliveries(accountID: accountID)
        guard !deliveries.isEmpty else { return }

        for delivery in deliveries {
            do {
                switch delivery.destination {
                case .direct:
                    _ = try await apiService.sendMessage(
                        to: delivery.destinationID,
                        body: delivery.body,
                        attachment: delivery.attachment,
                        replyToMessageID: delivery.replyTo?.id
                    )
                case .group:
                    _ = try await apiService.sendGroupChatMessage(
                        chatId: delivery.destinationID,
                        body: delivery.body,
                        attachment: delivery.attachment,
                        replyToMessageID: delivery.replyTo?.id
                    )
                }
                await offlineStore.removeDelivery(id: delivery.id, accountID: accountID)
            } catch is CancellationError {
                await offlineStore.releaseDeliveries(ids: deliveries.map(\.id))
                return
            } catch {
                await offlineStore.releaseDeliveries(ids: [delivery.id])
                if isOfflineTransportError(error) {
                    await offlineStore.releaseDeliveries(ids: deliveries.map(\.id))
                    return
                }
            }
        }
    }

    private var accountID: String {
        authManager.currentUserID ?? "authenticated-user"
    }

    private func fetchDirectConversationsResult() async -> Result<[MessageConversation], Error> {
        do {
            return .success(try await apiService.fetchMessageConversations())
        } catch {
            return .failure(error)
        }
    }

    private func fetchGroupChatsResult() async -> Result<[GroupChat], Error> {
        do {
            return .success(try await apiService.fetchGroupChats())
        } catch {
            return .failure(error)
        }
    }

    private func sortedThreads(_ threads: [MessageThread]) -> [MessageThread] {
        threads.sorted { left, right in
            switch (left.lastMessageDate, right.lastMessageDate) {
            case let (leftDate?, rightDate?):
                return leftDate > rightDate
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                return left.displayName < right.displayName
            }
        }
    }
}

/// Layout values for the inbox sections. Keeping this here documents the intentional visual separation.
enum MessageThreadLayout {
    /// Separates Direct Messages from Group Chats while keeping both on the same inbox screen.
    static let sectionSpacing: CGFloat = 24

    /// Separates individual conversations without placing them inside card rectangles.
    static let rowSpacing: CGFloat = 0
}

/// A labeled inbox section that keeps one-to-one conversations distinct from group chats.
struct MessageThreadSection: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String?
    let threads: [MessageThread]
    let mutedDirectUserIDs: Set<String>
    let mutedGroupChatIDs: Set<String>
    let apiService: KTPAPIService

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(AppFont.headline())
                    .foregroundStyle(MessageDesign.primary(for: colorScheme))
            }

            threadRows
        }
    }

    private var threadRows: some View {
        LazyVStack(spacing: MessageThreadLayout.rowSpacing) {
            ForEach(threads) { thread in
                NavigationLink(value: thread) {
                    MessageThreadCard(
                        thread: thread,
                        isMuted: isMuted(thread),
                        apiService: apiService
                    )
                }
                .buttonStyle(.plain)
                if thread.id != threads.last?.id {
                    Divider()
                        .padding(.leading, 67)
                }
            }
        }
    }

    private func isMuted(_ thread: MessageThread) -> Bool {
        switch thread {
        case .direct(let conversation):
            mutedDirectUserIDs.contains(conversation.userId)
        case .group(let chat):
            mutedGroupChatIDs.contains(chat.id)
        }
    }
}

struct MessageThreadCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let thread: MessageThread
    let isMuted: Bool
    let apiService: KTPAPIService

    private var profileID: String? {
        guard case .direct(let conversation) = thread else { return nil }
        return conversation.userId
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            threadAvatar

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Text(thread.displayName)
                        .font(AppFont.subheadline(weight: .semibold))
                        .foregroundStyle(MessageDesign.primary(for: colorScheme))
                        .lineLimit(2)

                    if isMuted {
                        Image(systemName: "bell.slash.fill")
                            .font(AppFont.caption(weight: .semibold))
                            .foregroundStyle(MessageDesign.muted(for: colorScheme))
                            .accessibilityLabel("Muted")
                    }
                }

                Text(thread.preview)
                    .font(AppFont.subheadline())
                    .foregroundStyle(MessageDesign.muted(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 12)

            if thread.unreadCount > 0 {
                Circle()
                    .fill(AppSurfaceColor.primaryControl)
                    .frame(width: 9, height: 9)
                    .accessibilityLabel("Unread")
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var threadAvatar: some View {
        if case .group(let chat) = thread {
            GroupChatAvatar(chat: chat, size: 51, apiService: apiService)
        } else {
            ProfileAvatarView(
                imageURL: thread.profileImageURL,
                profileID: profileID,
                name: thread.displayName,
                isGroup: false,
                size: 51,
                apiService: apiService
            )
        }
    }
}

struct GroupChatAvatar: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var avatarRepository: AvatarRepository
    let chat: GroupChat
    let size: CGFloat
    let apiService: KTPAPIService

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Circle()
                .fill(MessageDesign.avatarBackground(for: colorScheme))

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.3.fill")
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(MessageDesign.primary(for: colorScheme))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityLabel("\(chat.name) group photo")
        // The asset ID is part of the cache key. A replacement upload creates a
        // different asset, so this task and its URL-equivalent cache key update too.
        .task(id: "\(chat.id)-\(chat.photoAssetID ?? "no-photo")-\(Int(size * displayScale))") {
            await loadImage()
        }
    }

    @MainActor
    private func loadImage() async {
        guard let photoAssetID = chat.photoAssetID, !photoAssetID.isEmpty else {
            image = nil
            return
        }

        image = nil
        image = await avatarRepository.image(
            for: "group-chat-\(chat.id)-\(photoAssetID)",
            pointSize: size,
            displayScale: displayScale,
            loadData: { try await apiService.fetchGroupChatPhotoData(chatID: chat.id) }
        )
    }
}

struct ProfileAvatarView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var avatarRepository: AvatarRepository
    let imageURL: URL?
    let profileID: String?
    let name: String
    let isGroup: Bool
    let size: CGFloat
    let apiService: KTPAPIService

    @State private var image: UIImage?

    private var initials: String {
        let parts = name
            .split(separator: " ")
            .prefix(2)
            .compactMap(\.first)

        let value = String(parts).uppercased()
        return value.isEmpty ? "KT" : value
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(MessageDesign.avatarBackground(for: colorScheme))

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if isGroup {
                Image(systemName: "person.3.fill")
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(MessageDesign.primary(for: colorScheme))
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityLabel("\(name) profile picture")
        .task(id: "\(profileID ?? imageURL?.absoluteString ?? name)-\(Int(size * displayScale))") {
            await loadImage()
        }
    }

    private var fallback: some View {
        Text(initials)
            .font(AppFont.caption(weight: .bold))
            .foregroundStyle(MessageDesign.primary(for: colorScheme))
    }

    @MainActor
    private func loadImage() async {
        guard !isGroup else {
            image = nil
            return
        }

        let sourceID = profileID ?? imageURL?.absoluteString ?? name
        let avatar = await avatarRepository.image(
            for: sourceID,
            pointSize: size,
            displayScale: displayScale,
            loadData: {
                if let imageURL {
                    return try await URLSession.shared.data(from: imageURL).0
                }

                guard let profileID else { throw URLError(.badURL) }
                return try await apiService.fetchProfilePictureData(for: profileID)
            }
        )
        guard !Task.isCancelled else { return }
        image = avatar
    }
}
