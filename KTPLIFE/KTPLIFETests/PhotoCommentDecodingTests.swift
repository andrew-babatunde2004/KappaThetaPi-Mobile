import XCTest
@testable import KTPLIFE

@MainActor
final class PhotoCommentDecodingTests: XCTestCase {
    func testCommentDecodesNumericIDAndAuthor() throws {
        let data = Data(#"{"id":42,"photo_id":"photo-7","author_id":"member-3","author_name":"Alex Kim","body":"Great photo!","created_at":"2026-12-08T12:00:00Z"}"#.utf8)
        let comment = try JSONDecoder().decode(PhotoComment.self, from: data)

        XCTAssertEqual(comment.id, "42")
        XCTAssertEqual(comment.photoID, "photo-7")
        XCTAssertEqual(comment.authorID, "member-3")
        XCTAssertEqual(comment.authorName, "Alex Kim")
        XCTAssertEqual(comment.body, "Great photo!")
        XCTAssertNotNil(comment.createdAt)
    }
}
