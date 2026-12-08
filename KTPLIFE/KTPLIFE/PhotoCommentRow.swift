import SwiftUI

struct PhotoCommentRow: View {
    let comment: PhotoComment
    let canDelete: Bool
    let isDeleting: Bool
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading) {
                HStack {
                    Text(comment.authorName).bold()
                    if let createdAt = comment.createdAt {
                        Text(createdAt, style: .relative)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                Text(comment.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if canDelete {
                Button("Delete comment", systemImage: "trash", role: .destructive, action: delete)
                    .labelStyle(.iconOnly)
                    .tint(.white)
                    .disabled(isDeleting)
            }
        }
        .foregroundStyle(.white)
        .padding(.vertical)
    }
}
