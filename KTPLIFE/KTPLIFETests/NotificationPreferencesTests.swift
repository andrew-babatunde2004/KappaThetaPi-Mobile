import XCTest
@testable import KTPLIFE

@MainActor
final class NotificationPreferencesTests: XCTestCase {
    func testMissingNotificationPreferencesAreEnabled() throws {
        let preferences = try JSONDecoder().decode(NotificationPreferences.self, from: Data("{}".utf8))

        XCTAssertTrue(preferences.directMessagesEnabled, "Direct message notifications should be enabled by default.")
        XCTAssertTrue(preferences.announcementsEnabled)
        XCTAssertTrue(preferences.pollsEnabled)
        XCTAssertTrue(preferences.meetingsEnabled)
        XCTAssertTrue(preferences.eventsEnabled)
        XCTAssertTrue(preferences.eventRemindersEnabled)
        XCTAssertTrue(preferences.photosEnabled)
    }

    func testNotificationPreferencesSurviveSavingAndLoading() throws {
        let data = Data(#"{"direct_messages_enabled":false,"announcements_enabled":true,"polls_enabled":false,"meetings_enabled":true,"events_enabled":false,"event_reminders_enabled":false,"photos_enabled":true}"#.utf8)
        let decoded = try JSONDecoder().decode(NotificationPreferences.self, from: data)
        let roundTripped = try JSONDecoder().decode(NotificationPreferences.self, from: JSONEncoder().encode(decoded))

        XCTAssertEqual(decoded, roundTripped, "Saving and loading preferences should preserve every setting.")
        XCTAssertFalse(decoded.eventsEnabled)
        XCTAssertFalse(decoded.eventRemindersEnabled)
    }
}
