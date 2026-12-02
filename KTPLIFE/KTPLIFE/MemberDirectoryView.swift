//
//  MemberDirectoryView.swift
//  KTPLIFE
//

import SwiftUI

struct MemberDirectoryView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var avatarRepository: AvatarRepository
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @State private var directorySearchText = ""
    @State private var selectedGroup: MemberGroup?
    @State private var directoryMembers: [DirectoryMember] = []
    @State private var filteredDirectoryMembers: [DirectoryMember] = []
    @State private var isLoadingDirectory = false
    @State private var directoryLoadError: String?
    @State private var selectedMember: DirectoryMember?

    let messageMember: (DirectoryMember) -> Void
    let allowedGroups: [MemberGroup]?

    init(
        messageMember: @escaping (DirectoryMember) -> Void = { _ in },
        allowedGroups: [MemberGroup]? = nil
    ) {
        self.messageMember = messageMember
        self.allowedGroups = allowedGroups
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
        let service = apiService

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Find your people")
                        .font(.system(.largeTitle, design: .default, weight: .bold))
                        .foregroundStyle(DirectoryDesign.primary(for: colorScheme))
                    Text("Connect with members across the chapter")
                        .font(.subheadline)
                        .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                }
                .padding(.top, 12)

                DirectorySearchBar(searchText: $directorySearchText)

                DirectoryGroupFilters(
                    groups: availableGroups,
                    selectedGroup: $selectedGroup
                )

                HStack {
                    Text("Members")
                        .font(.headline)
                    Spacer()
                    if !isLoadingDirectory && directoryLoadError == nil {
                        Text(filteredDirectoryMembers.count, format: .number)
                            .font(.subheadline)
                            .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                    }
                }
                .foregroundStyle(DirectoryDesign.primary(for: colorScheme))

                if isLoadingDirectory {
                    DirectoryStatusCard(message: "Loading directory...")
                } else if let directoryLoadError {
                    DirectoryStatusCard(message: directoryLoadError)
                } else if filteredDirectoryMembers.isEmpty {
                    DirectoryStatusCard(
                        message: directorySearchText.isEmpty ?
                        "No members in the directory yet."
                        : "No members found matching '\(directorySearchText)'."
                    )
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredDirectoryMembers) { member in
                            DirectoryMemberCard(
                                member: member,
                                apiService: service,
                                messageMember: messageMember,
                                selectMember: { selectedMember = member }
                            )
                        }
                    }
                    .background(DirectoryDesign.cardBackground(for: colorScheme), in: .rect(cornerRadius: 16))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(DirectoryDesign.divider(for: colorScheme), lineWidth: 1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(DirectoryDesign.canvas(for: colorScheme))
        .task {
            await loadDirectoryMembers()
        }
        .onChange(of: directorySearchText) { _, _ in
            updateFilteredDirectoryMembers()
        }
        .onChange(of: allowedGroups) { _, _ in
            if let selectedGroup, !availableGroups.contains(selectedGroup) {
                self.selectedGroup = nil
            }
            updateFilteredDirectoryMembers()
        }
        .onChange(of: selectedGroup) { _, _ in
            updateFilteredDirectoryMembers()
        }
        .sheet(item: $selectedMember) { member in
            NavigationStack {
                MemberProfileView(
                    member: member,
                    apiService: service,
                    messageMember: { member in
                        selectedMember = nil
                        Task { @MainActor in
                            await Task.yield()
                            messageMember(member)
                        }
                    }
                )
            }
        }
    }

    private func updateFilteredDirectoryMembers() {
        let query = directorySearchText
            .trimmingCharacters(in: .whitespacesAndNewlines)

        filteredDirectoryMembers = directoryMembers.filter { member in
            guard allowedGroups?.contains(member.group) ?? true else { return false }
            guard selectedGroup == nil || member.group == selectedGroup else { return false }
            guard !query.isEmpty else { return true }

            return member.name.localizedStandardContains(query) ||
                member.role.localizedStandardContains(query) ||
                member.group.title.localizedStandardContains(query) ||
                (member.year?.localizedStandardContains(query) ?? false)
        }
    }

    private var availableGroups: [MemberGroup] {
        MemberGroup.allCases.filter { group in
            (allowedGroups?.contains(group) ?? true) && directoryMembers.contains { $0.group == group }
        }
    }

    private func replaceDirectoryMembers(with members: [DirectoryMember]) {
        directoryMembers = members
        updateFilteredDirectoryMembers()
    }

    @MainActor
    private func loadDirectoryMembers() async {
#if DEBUG
        if isPreview {
            replaceDirectoryMembers(with: DirectoryMember.previewSamples)
            directoryLoadError = nil
            return
        }
#endif

        isLoadingDirectory = true
        directoryLoadError = nil

        do {
            if authManager.currentUserGroup == .rush {
                // The server's leadership response can include chairs. Rushees see
                // only the e-board subset in the app.
                replaceDirectoryMembers(with: try await apiService.fetchLeadershipMembers()
                    .filter { $0.group == .eboard })
            } else {
                replaceDirectoryMembers(with: try await apiService.fetchDirectoryMembers())
            }
            prefetchInitialAvatars(from: directoryMembers)
        } catch {
            replaceDirectoryMembers(with: [])
            directoryLoadError = directoryErrorMessage(for: error)
        }

        isLoadingDirectory = false
    }

    private func prefetchInitialAvatars(from members: [DirectoryMember]) {
        let priorityMembers = Array(members.prefix(16))
        let service = apiService

        Task { @MainActor in
            for batchStart in stride(from: 0, to: priorityMembers.count, by: 4) {
                let batchEnd = min(batchStart + 4, priorityMembers.count)
                let batch = priorityMembers[batchStart..<batchEnd]

                await withTaskGroup(of: Void.self) { group in
                    for member in batch {
                        group.addTask { @MainActor in
                            _ = await avatarRepository.image(
                                for: member.id,
                                pointSize: 40,
                                displayScale: displayScale,
                                loadData: { try await service.fetchProfilePictureData(for: member.id) }
                            )
                        }
                    }
                }
            }
        }
    }

    private func directoryErrorMessage(for error: Error) -> String {
        if case AuthManagerError.notAuthenticated = error {
            return "Sign in with SSO to load the directory."
        }

        if case KTPAPIError.missingAccessToken = error {
            return "Sign in with SSO to load the directory."
        }

        if case KTPAPIError.badStatusCode(let statusCode, let body) = error {
            if statusCode == 401 || statusCode == 403 {
                return "Directory access was rejected by the API (\(statusCode)). Sign out and sign in again. \(body)"
            }

            return "Directory API failed with status \(statusCode). \(body)"
        }

        if case KTPAPIError.decodeFailed(let message) = error {
            return "Directory data did not match the app model. \(message)"
        }

        return "Could not load directory from the KTP API. \(error.localizedDescription)"
    }
}

    private struct DirectorySearchBar: View {
        @Environment(\.colorScheme) private var colorScheme
        @Binding var searchText: String

        var body: some View {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.body)
                    .foregroundStyle(DirectoryDesign.searchIcon(for: colorScheme))

                TextField("Search members", text: $searchText)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(DirectoryDesign.primary(for: colorScheme))

                if !searchText.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") {
                        searchText = ""
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
                DirectoryDesign.searchBackground(for: colorScheme),
                in: .capsule
            )
        }
    }

    private struct DirectoryGroupFilters: View {
        @Environment(\.colorScheme) private var colorScheme
        let groups: [MemberGroup]
        @Binding var selectedGroup: MemberGroup?

        var body: some View {
            if groups.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        filterButton("All", group: nil)
                        ForEach(groups) { group in
                            filterButton(group.title, group: group)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }

        private func filterButton(_ title: String, group: MemberGroup?) -> some View {
            let isSelected = selectedGroup == group
            return Button(title) {
                selectedGroup = group
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? .white : DirectoryDesign.blue(for: colorScheme))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                isSelected ? DirectoryDesign.blue(for: colorScheme) : DirectoryDesign.cardBackground(for: colorScheme),
                in: .capsule
            )
            .overlay {
                Capsule().strokeBorder(DirectoryDesign.blue(for: colorScheme).opacity(0.55), lineWidth: 1)
            }
        }
    }

    private struct DirectoryStatusCard: View {
        @Environment(\.colorScheme) private var colorScheme
        let message: String

        var body: some View {
            VStack(spacing: 12) {
                Image(systemName: "person.2.slash")
                    .font(.title2)
                    .foregroundStyle(DirectoryDesign.blue(for: colorScheme))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
            .background(DirectoryDesign.cardBackground(for: colorScheme), in: .rect(cornerRadius: 16))
        }
    }

    private struct DirectoryMemberCard: View {
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.openURL) private var openURL
        let member: DirectoryMember
        let apiService: KTPAPIService
        let messageMember: (DirectoryMember) -> Void
        let selectMember: () -> Void

        private var initials: String {
            let parts = member.name
                .split(separator: " ")
                .prefix(2)
                .compactMap(\.first)

            let value = String(parts).uppercased()
            return value.isEmpty ? "KT" : value
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 14) {
                Button(action: selectMember) {
                    HStack(alignment: .top, spacing: 12) {
                        DirectoryProfilePictureView(
                            member: member,
                            apiService: apiService,
                            initials: initials,
                            size: 56
                        )
                            .frame(width: 56, height: 56)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(member.name)
                                .font(.headline)
                                .foregroundStyle(DirectoryDesign.name(for: colorScheme))
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Text(member.role)
                                .font(.subheadline)
                                .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                                .lineLimit(2)

                            if let year = member.year?.nonEmptyTrimmed {
                                Text(year.allSatisfy(\.isNumber) ? "Class of \(year)" : year)
                                    .font(.caption)
                                    .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View \(member.name)'s profile")

                HStack(spacing: 10) {
                    Text(member.group.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    if let mailURL {
                        DirectoryMemberActionButton(systemImage: "envelope", label: "Email \(member.name)") {
                            openURL(mailURL)
                        }
                    }

                    if let linkedInURL = member.linkedInProfileURL {
                        DirectoryMemberActionButton(assetName: "Linkedin", label: "Open \(member.name)'s LinkedIn") {
                            openURL(linkedInURL)
                        }
                    }

                    Button("Message", systemImage: "message") {
                        messageMember(member)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DirectoryDesign.blue(for: colorScheme))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .overlay {
                        Capsule().strokeBorder(DirectoryDesign.blue(for: colorScheme), lineWidth: 1)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(DirectoryDesign.divider(for: colorScheme))
                    .frame(height: 1)
                    .padding(.leading, 84)
            }
        }

        private var mailURL: URL? {
            guard let email = member.email?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !email.isEmpty else {
                return nil
            }

            return URL(string: "mailto:\(email.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? email)")
        }
    }

    private struct DirectoryMemberActionButton: View {
        @Environment(\.colorScheme) private var colorScheme
        var systemImage: String?
        var assetName: String?
        let label: String
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                Group {
                    if let assetName {
                        Image(assetName)
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(DirectoryDesign.blue(for: colorScheme))
                            .padding(10)
                    } else if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DirectoryDesign.blue(for: colorScheme))
                    }
                }
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .overlay {
                Circle().strokeBorder(DirectoryDesign.divider(for: colorScheme), lineWidth: 1)
            }
            .accessibilityLabel(label)
        }
    }

    private struct DirectoryProfilePictureView: View {
        @EnvironmentObject private var avatarRepository: AvatarRepository
        @Environment(\.displayScale) private var displayScale
        let member: DirectoryMember
        let apiService: KTPAPIService
        let initials: String
        var size: CGFloat = 40

        @State private var image: UIImage?

        var body: some View {
            ZStack {
                Circle()
                    .fill(DirectoryDesign.avatarBackground)

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Text(initials)
                        .font(AppFont.footnote(weight: .bold))
                        .foregroundStyle(DirectoryDesign.avatarText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }
            .clipShape(Circle())
            .accessibilityLabel("\(member.name) profile picture")
            .task(id: "\(member.id)-\(Int(size * displayScale))") {
                await loadProfilePicture()
            }
        }

        @MainActor
        private func loadProfilePicture() async {
            let avatar = await avatarRepository.image(
                for: member.id,
                pointSize: size,
                displayScale: displayScale,
                loadData: { try await apiService.fetchProfilePictureData(for: member.id) }
            )
            guard !Task.isCancelled else { return }
            image = avatar
        }
    }

    private struct MemberProfileView: View {
        @Environment(\.openURL) private var openURL
        @Environment(\.colorScheme) private var colorScheme
        @EnvironmentObject private var authManager: AuthManager
        @State private var reportTarget: ReportTarget?
        @State private var isBlocked = false
        @State private var isUpdatingBlock = false
        @State private var showsBlockConfirmation = false
        @State private var blockErrorMessage: String?

        let member: DirectoryMember
        let apiService: KTPAPIService
        let messageMember: (DirectoryMember) -> Void

        private var mailURL: URL? {
            guard let email = (member.email ?? member.personalEmail)?.nonEmptyTrimmed else {
                return nil
            }

            return URL(string: "mailto:\(email.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? email)")
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    profileHeader
                    communicationActions

                    if let aboutMe = member.aboutMe?.nonEmptyTrimmed {
                        profileSection(title: "About") {
                            Text(aboutMe)
                                .font(AppFont.subheadline())
                                .foregroundStyle(DirectoryDesign.primary(for: colorScheme))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if !details.isEmpty {
                        profileSection(title: "Details") {
                            VStack(spacing: 0) {
                                profileDetailDivider

                                ForEach(details) { detail in
                                    detailRow(detail.title, detail.value)

                                    profileDetailDivider
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    moderationActions
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 44)
            }
            .navigationTitle("Member Profile")
            .navigationBarTitleDisplayMode(.inline)
            .background(DirectoryDesign.canvas(for: colorScheme))
            .sheet(item: $reportTarget) { target in
                ReportContentSheet(target: target)
            }
            .task {
                await loadBlockState()
            }
            .confirmationDialog(
                "Block \(member.name)?",
                isPresented: $showsBlockConfirmation,
                titleVisibility: .visible
            ) {
                Button("Block Member", role: .destructive) {
                    Task { await setBlocked(true) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "They will not be able to start new direct messages with you. " +
                    "Their messages will be hidden from your conversation and group-chat views."
                )
            }
        }

        private var profileHeader: some View {
            VStack(alignment: .leading, spacing: 0) {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                DirectoryDesign.blue(for: colorScheme),
                                DirectoryDesign.blue(for: colorScheme).opacity(0.55)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 86)

                VStack(alignment: .leading, spacing: 7) {
                    DirectoryProfilePictureView(member: member, apiService: apiService, initials: initials, size: 88)
                        .frame(width: 88, height: 88)
                        .overlay {
                            Circle().strokeBorder(DirectoryDesign.cardBackground(for: colorScheme), lineWidth: 3)
                        }
                        .padding(.top, -42)

                    Text(member.name)
                        .font(.title2.bold())
                        .foregroundStyle(DirectoryDesign.name(for: colorScheme))

                    Text(member.role)
                        .font(.subheadline)
                        .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))

                    Text(member.group.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DirectoryDesign.blue(for: colorScheme))

                    if let username = member.username?.nonEmptyTrimmed {
                        Text("@\(username)")
                            .font(.caption)
                            .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DirectoryDesign.cardBackground(for: colorScheme), in: .rect(cornerRadius: 16))
            .clipShape(.rect(cornerRadius: 16))
        }

        private var communicationActions: some View {
            HStack(spacing: 10) {
                profileAction(
                    "Message",
                    systemImage: "message.fill",
                    isPrimary: true,
                    isEnabled: !isBlocked && !isUpdatingBlock
                ) {
                    messageMember(member)
                }

                profileAction("Email", systemImage: "envelope.fill", isEnabled: mailURL != nil) {
                    if let mailURL { openURL(mailURL) }
                }

                profileAction("LinkedIn", assetName: "Linkedin", isEnabled: member.linkedInProfileURL != nil) {
                    if let linkedInURL = member.linkedInProfileURL { openURL(linkedInURL) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func profileAction(
            _ title: String,
            systemImage: String? = nil,
            assetName: String? = nil,
            isPrimary: Bool = false,
            isEnabled: Bool,
            action: @escaping () -> Void
        ) -> some View {
            Button(action: action) {
                HStack(spacing: 7) {
                    Group {
                        if let assetName {
                            Image(assetName)
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(isPrimary ? Color.white : DirectoryDesign.blue(for: colorScheme))
                        } else if let systemImage {
                            Image(systemName: systemImage)
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .frame(width: 17, height: 17)
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 42)
                .foregroundStyle(isPrimary ? Color.white : DirectoryDesign.blue(for: colorScheme))
                .background(
                    isPrimary
                        ? DirectoryDesign.blue(for: colorScheme)
                        : DirectoryDesign.cardBackground(for: colorScheme),
                    in: .capsule
                )
                .overlay {
                    Capsule().strokeBorder(DirectoryDesign.blue(for: colorScheme), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.42)
        }

        @ViewBuilder
        private func profileSection<Content: View>(
            title: String,
            @ViewBuilder content: () -> Content
        ) -> some View {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(AppFont.headline())
                    .foregroundStyle(DirectoryDesign.name(for: colorScheme))

                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(DirectoryDesign.cardBackground(for: colorScheme), in: .rect(cornerRadius: 16))
        }

        @ViewBuilder
        private var moderationActions: some View {
            if member.id != authManager.currentUserID {
                VStack(alignment: .leading, spacing: 12) {
                    Divider()

                    Button(isBlocked ? "Unblock Member" : "Block Member", role: isBlocked ? nil : .destructive) {
                        if isBlocked {
                            Task { await setBlocked(false) }
                        } else {
                            showsBlockConfirmation = true
                        }
                    }
                    .disabled(isUpdatingBlock)
                    .font(AppFont.footnote(weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button("Report Member", role: .destructive) {
                        reportTarget = .user(member)
                    }
                    .font(AppFont.footnote(weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if let blockErrorMessage {
                        Text(blockErrorMessage)
                            .font(AppFont.footnote())
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        @MainActor
        private func loadBlockState() async {
            do {
                isBlocked = try await apiService.fetchBlockedUserIDs().contains(member.id)
            } catch is CancellationError {
                return
            } catch {
                blockErrorMessage = "Could not load block status."
            }
        }

        @MainActor
        private func setBlocked(_ shouldBlock: Bool) async {
            guard !isUpdatingBlock else { return }
            isUpdatingBlock = true
            blockErrorMessage = nil

            do {
                if shouldBlock {
                    try await apiService.blockUser(id: member.id)
                } else {
                    try await apiService.unblockUser(id: member.id)
                }
                isBlocked = shouldBlock
            } catch {
                blockErrorMessage = shouldBlock
                    ? "Could not block this member. Please try again."
                    : "Could not unblock this member. Please try again."
            }

            isUpdatingBlock = false
        }

        private var initials: String {
            let value = String(member.name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased()
            return value.isEmpty ? "KT" : value
        }

        private var details: [MemberProfileDetail] {
            var values = [MemberProfileDetail(title: "Membership", value: member.group.title)]
            values.appendIfPresent(title: "Executive title", value: member.executiveTitle)
            values.appendIfPresent(
                title: "Chairs",
                value: member.chairedCommittees.isEmpty ? nil : member.chairedCommittees.joined(separator: ", ")
            )
            values.appendIfPresent(title: "Major", value: member.major)
            values.appendIfPresent(title: "Graduation", value: member.graduationDate)
            values.appendIfPresent(title: "Pledge class", value: member.pledgeClass)
            values.appendIfPresent(title: "UGA email", value: member.email)
            values.appendIfPresent(title: "Personal email", value: member.personalEmail)
            values.appendIfPresent(title: "Phone", value: member.phone)
            values.appendIfPresent(title: "Date of birth", value: member.dateOfBirth)
            return values
        }

        private func detailRow(_ title: String, _ value: String) -> some View {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AppFont.caption(weight: .bold))
                    .foregroundStyle(DirectoryDesign.secondary(for: colorScheme))

                Text(value)
                    .font(AppFont.subheadline())
                    .foregroundStyle(DirectoryDesign.primary(for: colorScheme))
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
        }

        private var profileDetailDivider: some View {
            Rectangle()
                .fill(DirectoryDesign.divider(for: colorScheme))
                .frame(height: 0.5)
        }
    }

private struct MemberProfileDetail: Identifiable {
    let title: String
    let value: String
    var id: String { title }
}

private extension Array where Element == MemberProfileDetail {
    mutating func appendIfPresent(title: String, value: String?) {
        guard let value = value?.nonEmptyTrimmed else { return }
        append(MemberProfileDetail(title: title, value: value))
    }
}

private enum DirectoryDesign {
    static var avatarBackground: Color { Color(red: 0.906, green: 0.953, blue: 1) }
    static var avatarText: Color { Color(red: 0.039, green: 0.400, blue: 0.761) }

    static func canvas(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.106, green: 0.122, blue: 0.137)
            : Color(red: 0.953, green: 0.949, blue: 0.937)
    }

    static func blue(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.439, green: 0.710, blue: 0.976)
            : Color(red: 0.039, green: 0.400, blue: 0.761)
    }

    static func divider(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color.white.opacity(0.13) : Color(red: 0.878, green: 0.875, blue: 0.863)
    }

    static func primary(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .white : .black.opacity(0.9)
    }

    static func secondary(for colorScheme: ColorScheme) -> Color {
        primary(for: colorScheme).opacity(0.63)
    }

    static func name(for colorScheme: ColorScheme) -> Color {
        primary(for: colorScheme)
    }

    static func searchIcon(for colorScheme: ColorScheme) -> Color {
        primary(for: colorScheme).opacity(0.52)
    }

    static func searchBackground(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color.white.opacity(0.1) : Color(red: 0.929, green: 0.929, blue: 0.929)
    }

    static func cardBackground(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(red: 0.114, green: 0.133, blue: 0.149) : .white
    }

}

private extension DirectoryMember {
    var linkedInProfileURL: URL? {
        guard var value = linkedinURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }

        if value.hasPrefix("@") {
            value.removeFirst()
        }

        if !value.contains("://") {
            if value.lowercased().contains("linkedin.com") {
                value = "https://\(value)"
            } else {
                let encodedHandle = value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
                value = "https://www.linkedin.com/in/\(encodedHandle)"
            }
        }

        guard let url = URL(string: value),
              let host = url.host?.lowercased(),
              host == "linkedin.com" || host.hasSuffix(".linkedin.com") else {
            return nil
        }

        return url
    }
}

#if DEBUG
#Preview("Member Directory") {
    MemberDirectoryView()
        .padding(20)
        .background(AppTab.directory.theme.previewBackground())
        .environmentObject(AuthManager.previewSignedOut)
        .environmentObject(AvatarRepository())
}
#endif
