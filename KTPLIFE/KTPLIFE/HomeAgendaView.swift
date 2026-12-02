import SwiftUI

struct HomeAgendaView: View {
    let events: [CalendarEvent]
    let isLoading: Bool
    let errorMessage: String?
    let countLabel: String
    let openEvent: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(
                title: "This week",
                trailingText: !isLoading && errorMessage == nil ? countLabel : nil
            )

            VStack(spacing: 0) {
                if isLoading {
                    HomeStatusRow(
                        title: "Loading chapter events...",
                        systemImage: "calendar.badge.clock"
                    )
                } else if let errorMessage {
                    HomeStatusRow(
                        title: errorMessage,
                        systemImage: "exclamationmark.circle"
                    )
                } else if events.isEmpty {
                    HomeStatusRow(
                        title: "No chapter events this week.",
                        systemImage: "calendar"
                    )
                } else {
                    ForEach(events.enumerated(), id: \.element.id) { index, event in
                        HomeEventRow(event: event) {
                            openEvent(event.id)
                        }

                        if index < events.count - 1 {
                            Divider()
                                .padding(.leading, 88)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .modifier(HomeAgendaSurface())
        }
    }

}
