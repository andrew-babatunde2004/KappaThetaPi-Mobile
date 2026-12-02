import SwiftUI

struct HomeResourcesView: View {
    let showDocuments: () -> Void
    let showCommittees: () -> Void
    let showPolls: () -> Void
    let showAnnouncements: () -> Void
    let showCareers: () -> Void
    let showMeetings: () -> Void
    let showInterviews: () -> Void
    let activeGroup: MemberGroup?

    private var canAccessFilesAndPhotos: Bool {
        activeGroup?.canAccessFilesAndPhotos != false
    }

    private var canAccessCommittees: Bool {
        activeGroup?.canAccessCommittees != false
    }

    private var canAccessMeetings: Bool {
        activeGroup?.canAccessMeetings != false
    }

    private var canAccessAttendance: Bool {
        activeGroup?.canAccessAttendance != false
    }

    private var canAccessInterviews: Bool {
        activeGroup == .rush
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HomeSectionHeader(title: "Chapter resources")

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 145), spacing: 12)],
                spacing: 12
            ) {
                if canAccessFilesAndPhotos {
                    HomeNavigationItem(
                        title: "Documents",
                        systemImage: "doc.on.doc.fill",
                        action: showDocuments
                    )
                }

                if canAccessCommittees {
                    HomeNavigationItem(
                        title: "Committees",
                        systemImage: "person.3.fill",
                        action: showCommittees
                    )
                }

                HomeNavigationItem(
                    title: "Polls",
                    systemImage: "chart.bar.fill",
                    action: showPolls
                )

                HomeNavigationItem(
                    title: "Announcements",
                    systemImage: "megaphone.fill",
                    action: showAnnouncements
                )

                HomeNavigationItem(
                    title: "Career Resources",
                    systemImage: "briefcase.fill",
                    action: showCareers
                )
                .gridCellColumns(canAccessMeetings ? 1 : 2)

                if canAccessMeetings {
                    HomeNavigationItem(
                        title: "Meetings",
                        systemImage: "person.2.badge.gearshape",
                        action: showMeetings
                    )
                }

                if canAccessInterviews {
                    HomeNavigationItem(
                        title: "Interviews",
                        systemImage: "person.crop.rectangle.stack",
                        action: showInterviews
                    )
                    .gridCellColumns(2)
                }
            }
        }
    }

}
