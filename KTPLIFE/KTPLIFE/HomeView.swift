//
//  HomeView.swift
//  KTPLIFE
//

import SwiftUI

struct HomeView: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var authManager: AuthManager
    @State private var events: [CalendarEvent] = []
    @State private var weekEvents: [CalendarEvent] = []
    @State private var isLoadingEvents = false
    @State private var eventsErrorMessage: String?
    @State private var homepageSlides: [HomepageSlide] = []
    @State private var isLoadingHomepageSlides = false

    let showDocuments: () -> Void
    let showCommittees: () -> Void
    let showPolls: () -> Void
    let showAnnouncements: () -> Void
    let showCareers: () -> Void
    let showMeetings: () -> Void
    let showInterviews: () -> Void
    let openQRScanner: () -> Void
    let openEvent: (String) -> Void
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

    private var calendarService: CalendarNetworkService {
        CalendarNetworkService(accessTokenProvider: { [authManager] in
            try await authManager.validAccessToken()
        })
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

        GeometryReader { viewport in
            let heroHeight = HomeHeroConfiguration.height(for: viewport.size)
            let showsHero = isLoadingHomepageSlides || !homepageSlides.isEmpty

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if isLoadingHomepageSlides {
                        HomeHeroSlideshowLoadingView(height: heroHeight)
                    } else if !homepageSlides.isEmpty {
                        HomeHeroSlideshow(
                            slides: homepageSlides,
                            apiService: service,
                            width: viewport.size.width,
                            height: heroHeight,
                            topSafeAreaInset: viewport.safeAreaInsets.top,
                            reduceTransparency: reduceTransparency,
                            showsAttendanceScanner: canAccessAttendance,
                            openQRScanner: openQRScanner
                        )
                    }

                    VStack(alignment: .leading, spacing: 24) {
                        heroSection
                        homeNavigation
                        thisWeekSection
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await loadEvents()
                await loadHomepageSlides()
            }
            // Only the artwork extends behind the status bar. Without a hero,
            // keep the greeting below the normal top safe area.
            .ignoresSafeArea(edges: showsHero ? .top : [])
        }
        .task {
            await loadEvents()
        }
        .task {
            await loadCurrentProfile()
        }
        .task {
            await loadHomepageSlides()
        }
    }

    private var heroSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(todayLabel.uppercased())
                .font(AppFont.caption(weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(HomeDesign.accent)

            Text(greeting)
                .font(AppFont.largeTitle(25))
                .foregroundStyle(HomeDesign.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var thisWeekSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(
                title: "This week",
                trailingText: !isLoadingEvents && eventsErrorMessage == nil ? eventCountLabel : nil
            )

            VStack(spacing: 0) {
                if isLoadingEvents {
                    HomeStatusRow(title: "Loading chapter events...", systemImage: "calendar.badge.clock")
                } else if let eventsErrorMessage {
                    HomeStatusRow(title: eventsErrorMessage, systemImage: "exclamationmark.circle")
                } else if visibleWeekEvents.isEmpty {
                    HomeStatusRow(title: "No chapter events this week.", systemImage: "calendar")
                } else {
                    ForEach(visibleWeekEvents.enumerated(), id: \.element.id) { index, event in
                        HomeEventRow(event: event) {
                            openEvent(event.id)
                        }

                        if index < visibleWeekEvents.count - 1 {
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

    private var homeNavigation: some View {
        VStack(alignment: .leading, spacing: 14) {
            HomeSectionHeader(title: "Chapter resources")

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 12
            ) {
                if canAccessFilesAndPhotos {
                    HomeNavigationItem(title: "Documents", systemImage: "doc.on.doc.fill", action: showDocuments)
                }

                if canAccessCommittees {
                    HomeNavigationItem(title: "Committees", systemImage: "person.3.fill", action: showCommittees)
                }

                HomeNavigationItem(title: "Polls", systemImage: "chart.bar.fill", action: showPolls)
                HomeNavigationItem(title: "Announcements", systemImage: "megaphone.fill", action: showAnnouncements)

                HomeNavigationItem(title: "Career Resources", systemImage: "briefcase.fill", action: showCareers)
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

    private var todayLabel: String {
        Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private var greeting: String {
        let salutation: String
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12:
            salutation = "Good morning"
        case 12..<17:
            salutation = "Good afternoon"
        default:
            salutation = "Good evening"
        }

        guard let preferredUsername = authManager.currentUserPreferredUsername else {
            return "\(salutation)."
        }

        return "\(salutation), \(preferredUsername)."
    }

    private var eventCountLabel: String {
        weekEvents.count == 1 ? "1 EVENT" : "\(weekEvents.count) EVENTS"
    }

    private func eventsInCurrentWeek(from events: [CalendarEvent]) -> [CalendarEvent] {
        let now = Date.now
        guard let week = Calendar.current.dateInterval(of: .weekOfYear, for: now) else {
            return []
        }

        return events
            .filter { $0.endDate > now && $0.startDate < week.end }
            .sorted { $0.startDate < $1.startDate }
    }

    private var visibleWeekEvents: [CalendarEvent] {
        Array(weekEvents.prefix(3))
    }

    private func replaceEvents(with events: [CalendarEvent]) {
        self.events = events
        weekEvents = eventsInCurrentWeek(from: events)
    }

    @MainActor
    private func loadEvents() async {
#if DEBUG
        if isPreview {
            replaceEvents(with: CalendarEvent.previewSamples)
            eventsErrorMessage = nil
            return
        }
#endif

        isLoadingEvents = true
        defer { isLoadingEvents = false }
        eventsErrorMessage = nil

        do {
            replaceEvents(with: try await calendarService.fetchCalendarEvents())
        } catch is CancellationError {
            return
        } catch {
            replaceEvents(with: [])
            eventsErrorMessage = "Could not load this week's events."
        }

        isLoadingEvents = false
    }

    @MainActor
    private func loadCurrentProfile() async {
        guard !isPreview else { return }

        do {
            let profile = try await apiService.fetchCurrentUserProfile()
            guard !Task.isCancelled else { return }
            authManager.updateCurrentUserProfile(profile)
        } catch {
            // The token claim remains the greeting fallback if the profile endpoint is unavailable.
        }
    }

    @MainActor
    private func loadHomepageSlides() async {
        guard !isPreview else { return }

        isLoadingHomepageSlides = true
        defer { isLoadingHomepageSlides = false }

        do {
            homepageSlides = try await apiService.fetchHomepageSlides()
        } catch is CancellationError {
            return
        } catch {
            // A missing highlight is non-blocking; the rest of Home remains usable.
            homepageSlides = []
        }
    }

}

#if DEBUG
#Preview("Home — Light") {
    HomeView(
        showDocuments: {},
        showCommittees: {},
        showPolls: {},
        showAnnouncements: {},
        showCareers: {},
        showMeetings: {},
        showInterviews: {},
        openQRScanner: {},
        openEvent: { _ in },
        activeGroup: nil
    )
        .padding(.horizontal, 24)
        .background(AppTab.home.theme.previewBackground(.light))
        .environment(\.pageTheme, AppTab.home.theme)
        .environmentObject(AuthManager.previewSignedOut)
        .preferredColorScheme(.light)
}

#Preview("Home — Dark") {
    HomeView(
        showDocuments: {},
        showCommittees: {},
        showPolls: {},
        showAnnouncements: {},
        showCareers: {},
        showMeetings: {},
        showInterviews: {},
        openQRScanner: {},
        openEvent: { _ in },
        activeGroup: nil
    )
        .padding(.horizontal, 24)
        .background(AppTab.home.theme.previewBackground(.dark))
        .environment(\.pageTheme, AppTab.home.theme)
        .environmentObject(AuthManager.previewSignedOut)
        .preferredColorScheme(.dark)
}
#endif
