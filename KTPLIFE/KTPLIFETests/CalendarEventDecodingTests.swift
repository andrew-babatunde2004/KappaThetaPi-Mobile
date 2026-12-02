import XCTest
@testable import KTPLIFE

@MainActor
final class CalendarEventDecodingTests: XCTestCase {
    func testEventWithStringIDAndRSVPDetailsLoads() throws {
        let data = Data(#"{"id":"42","title":"Mixer","startDate":"2026-12-01T18:00:00Z","endDate":"2026-12-01T20:00:00Z","requiresRsvp":true,"canRsvp":true,"myRsvp":"going"}"#.utf8)
        let event = try Self.decoder().decode(CalendarEvent.self, from: data)

        XCTAssertEqual(event.id, "42")
        XCTAssertEqual(event.title, "Mixer")
        XCTAssertTrue(event.requiresRSVP)
        XCTAssertTrue(event.canRSVP)
        XCTAssertEqual(event.myRSVP, .going)
        XCTAssertNil(event.location)
    }

    func testEventWithNumericIDAndLegacyLinkLoads() throws {
        let data = Data(#"{"id":7,"title":"Workshop","startDate":"2026-12-01T18:00:00Z","link":"https://example.com"}"#.utf8)
        let event = try Self.decoder().decode(CalendarEvent.self, from: data)

        XCTAssertEqual(event.id, "7")
        XCTAssertEqual(event.endDate, event.startDate, "An event without an end date should use its start date.")
        XCTAssertEqual(event.url?.absoluteString, "https://example.com")
        XCTAssertFalse(event.requiresRSVP)
        XCTAssertNil(event.myRSVP)
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
