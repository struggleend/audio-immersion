import Foundation
import SwiftData

@Model
final class ListeningSession {
    @Attribute(.unique) var id: UUID
    var date: Date
    var durationSeconds: TimeInterval
    var trackID: UUID?
    var trackTitle: String

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        durationSeconds: TimeInterval,
        trackID: UUID? = nil,
        trackTitle: String = ""
    ) {
        self.id = id
        self.date = date
        self.durationSeconds = durationSeconds
        self.trackID = trackID
        self.trackTitle = trackTitle
    }
}
