import Foundation
import SwiftData

@Model
final class Playlist {
    @Attribute(.unique) var id: UUID
    var title: String
    var subtitle: String
    var createdAt: Date
    var trackIDs: [UUID]

    init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "",
        createdAt: Date = Date(),
        trackIDs: [UUID] = []
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.createdAt = createdAt
        self.trackIDs = trackIDs
    }
}
