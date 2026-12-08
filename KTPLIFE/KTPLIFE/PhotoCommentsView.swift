import SwiftUI

struct PhotoCommentsView: View {
    let photo: PhotoItem
    let photoService: PhotoService
    let currentUserID: String?
    let close: () -> Void

    @State private var comments: [PhotoComment] = []
    @State private var draft = ""
    @State private var isLoading = true
    @State private var isPosting = false
    @State private var deletingIDs: Set<String> = []
    @State private var errorMessage: String?

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("Comments")
                        .font(.title2)
                        .bold()
                    Spacer()
                    Button("Close comments", systemImage: "xmark", action: close)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                        .tint(.white)
                }
                .padding()

                Rectangle()
                    .fill(.white.opacity(0.2))
                    .frame(height: 1)

                if isLoading && comments.isEmpty {
                    ProgressView("Loading comments")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if comments.isEmpty && errorMessage == nil {
                    VStack {
                        Image(systemName: "bubble.right")
                            .font(.largeTitle)
                        Text("No comments yet")
                            .font(.headline)
                        Text("Start the conversation about this photo.")
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading) {
                            ForEach(comments) { comment in
                                PhotoCommentRow(
                                    comment: comment,
                                    canDelete: comment.authorID == currentUserID,
                                    isDeleting: deletingIDs.contains(comment.id),
                                    delete: { Task { await deleteComment(comment) } }
                                )
                                Rectangle()
                                    .fill(.white.opacity(0.2))
                                    .frame(height: 1)
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                if let errorMessage {
                    HStack {
                        Text(errorMessage)
                            .font(.footnote)
                        Spacer()
                        if comments.isEmpty {
                            Button("Retry") { Task { await loadComments() } }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom)
                }

                HStack {
                    TextField("Add a comment", text: $draft, axis: .vertical)
                        .lineLimit(1...4)
                        .submitLabel(.send)
                        .onSubmit { Task { await postComment() } }
                        .tint(.white)

                    Button("Post", systemImage: "arrow.up.circle.fill") {
                        Task { await postComment() }
                    }
                    .labelStyle(.iconOnly)
                    .disabled(trimmedDraft.isEmpty || isPosting)
                    .accessibilityLabel("Post comment")
                }
                .padding()
                .background(.white.opacity(0.15), in: .rect(cornerRadius: 18))
                .padding()
            }
            .foregroundStyle(.white)
        }
        .task(id: photo.id) { await loadComments() }
    }

    @MainActor
    private func loadComments() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            comments = try await photoService.fetchComments(for: photo.id)
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "Couldn’t load comments."
        }
    }

    @MainActor
    private func postComment() async {
        let body = trimmedDraft
        guard !body.isEmpty, !isPosting else { return }
        isPosting = true
        errorMessage = nil
        defer { isPosting = false }

        do {
            let comment = try await photoService.postComment(body, for: photo.id)
            comments.append(comment)
            draft = ""
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "Couldn’t post your comment. Please try again."
        }
    }

    @MainActor
    private func deleteComment(_ comment: PhotoComment) async {
        guard comment.authorID == currentUserID,
              deletingIDs.insert(comment.id).inserted else { return }
        errorMessage = nil
        defer { deletingIDs.remove(comment.id) }

        do {
            try await photoService.deleteComment(comment.id, for: photo.id)
            comments.removeAll { $0.id == comment.id }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "Couldn’t delete the comment. Please try again."
        }
    }
}
