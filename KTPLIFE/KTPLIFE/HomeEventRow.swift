import SwiftUI

struct HomeEventRow: View {
    let event: CalendarEvent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 16) {
                VStack(spacing: 2) {
                    Text(event.startDate.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption)
                        .textCase(.uppercase)

                    Text(event.startDate.formatted(.dateTime.day()))
                        .font(.title3)
                }
                .foregroundStyle(HomeDesign.accent)
                .frame(width: 56, height: 58)
                .background(
                    HomeDesign.accent.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )

                VStack(alignment: .leading, spacing: 7) {
                    Text(event.title)
                        .font(.headline)
                        .foregroundStyle(HomeDesign.primaryText)
                        .lineLimit(2)

                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.body)

                        Text(eventTimeLabel)
                            .font(.footnote)
                    }
                    .foregroundStyle(HomeDesign.secondaryText)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.body)
                    .foregroundStyle(HomeDesign.secondaryText)
            }
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Open \(event.title) in Calendar")
        .accessibilityHint("Switches to the Calendar tab and opens the event details")
    }

    private var eventTimeLabel: String {
        if Calendar.current.isDate(event.startDate, inSameDayAs: event.endDate) {
            let start = event.startDate.formatted(date: .omitted, time: .shortened)
            let end = event.endDate.formatted(date: .omitted, time: .shortened)
            return start == end ? start : "\(start)–\(end)"
        }

        return event.startDate.formatted(date: .abbreviated, time: .shortened)
    }
}
