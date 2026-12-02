# Message views

The former 3,218-line `MessageThreadsView.swift` is split by screen responsibility. The inbox and conversation retain their existing API, offline, mute, and navigation behavior; presentation and supporting types now live beside the view that owns them.

| View | File | Responsibility and change |
| --- | --- | --- |
| `MessageThreadsView` | `MessageThreadsView.swift` | Loads direct and group conversations, cached inbox data, and mute state. Keeps the inbox entry point. |
| `MessageThreadSection` | `MessageThreadsView.swift` | Groups direct and group rows. Rows now use quiet separators and tighter section spacing. |
| `MessageThreadCard` | `MessageThreadsView.swift` | Shows avatar, name, preview, mute state, and unread mark. Allows a two-line name at larger text sizes and combines the row for VoiceOver. |
| `GroupChatAvatar`, `ProfileAvatarView` | `MessageThreadsView.swift` | Loads inbox avatars; still falls back to initials. |
| `MessageConversationView` | `MessageConversationView.swift` | Owns one thread's messages, pagination, offline delivery, reactions, reporting, muting, blocking, and deletion. |
| `MessageDeleteConfirmationOverlay` | `MessageConversationStatesView.swift` | Confirms deletion in context. |
| `ConversationEmptyState`, `ConversationLoadFailure` | `MessageConversationStatesView.swift` | Shows empty and retry states for the timeline. |
| `GroupChatDetailsView` | `GroupChatDetailsView.swift` | Shows membership and group photo controls. |
| `AddGroupChatMembersView` | `GroupChatDetailsView.swift` | Searches and adds eligible members. |
| `MessageReplyPreview`, `MessageReplyComposerPreview` | `MessageBubbleView.swift` | Shows reply context in the timeline and composer. |
| `MessageReactionDetailsView` | `MessageBubbleView.swift` | Shows who reacted to a message. |
| `MessageBubble` | `MessageBubbleView.swift` | Renders message content and actions. Body text now uses Dynamic Type's body style, bubbles have more room, and reaction targets are taller. |
| `MessageAttachmentPreview`, `AnimatedGIFView`, `MessageAttachmentDraftPreview` | `MessageBubbleView.swift` | Renders sent and staged image or GIF attachments. |
| `CustomReactionPicker` | `MessageReactionPickerView.swift` | Chooses an emoji. Category selection now has VoiceOver selected state and selection feedback. |
| `AuthenticatedMessageAvatar` | `MessageAvatarStatusView.swift` | Loads an authenticated sender avatar for a bubble. |
| `MessageOfflineBanner`, `MessagesStatusCard` | `MessageAvatarStatusView.swift` | Shows offline, loading, and error status. Status copy is now inline instead of framed by another card. |
| `MessageComposerView` | `MessageComposerView.swift` | Keeps draft and attachment state separate from timeline updates. Image and send controls now have 44-point tap targets, and successful sends provide quiet haptic feedback. |

`MessageDesign.swift` contains shared semantic colors, surfaces, relative time formatting, and error copy. Bubble borders and the sent fill are softer in both appearances. The two `DESIGN-swiftui*.md` references informed compact inbox rows, readable message text, subtle selection feedback, and labeled controls. Their brand palettes and proprietary typography were not imported; KTP's semantic colors continue to support the app's appearance setting.

`MessageTimelineModels.swift` holds pagination, merge, grouping, and scroll request values used by the conversation. They are separate from the SwiftUI states and the network flow.
