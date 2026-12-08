import Foundation

struct PhotoComment: Identifiable, Decodable {
    let id: String
    let photoID: String?
    let authorID: String
    let authorName: String
    let body: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case photoID = "photo_id"
        case authorID = "author_id"
        case authorName = "author_name"
        case body
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let stringID = try? container.decode(String.self, forKey: .id) {
            id = stringID
        } else {
            id = String(try container.decode(Int.self, forKey: .id))
        }
        photoID = try container.decodeIfPresent(String.self, forKey: .photoID)
        authorID = try container.decode(String.self, forKey: .authorID)
        authorName = try container.decode(String.self, forKey: .authorName)
        body = try container.decode(String.self, forKey: .body)

        if let timestamp = try container.decodeIfPresent(String.self, forKey: .createdAt) {
            createdAt = try? Date(timestamp, strategy: .iso8601)
        } else {
            createdAt = nil
        }
    }
}
