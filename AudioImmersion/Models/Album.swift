import Foundation
import SwiftData

@Model
final class Album {
    @Attribute(.unique) var id: UUID
    var title: String
    var isFolderBacked: Bool
    var folderBookmarkData: Data?
    var folderPathDisplay: String?
    var accentHex: String
    @Attribute(.externalStorage) var coverImageData: Data?
    var createdAt: Date
    var lastPlayedAt: Date?
    var lastPlayedTrackID: UUID?
    var isPinned: Bool

    @Relationship(deleteRule: .cascade, inverse: \Track.album)
    var tracks: [Track] = []

    init(
        id: UUID = UUID(),
        title: String,
        isFolderBacked: Bool = false,
        folderBookmarkData: Data? = nil,
        folderPathDisplay: String? = nil,
        accentHex: String = "F27D4F",
        coverImageData: Data? = nil,
        createdAt: Date = Date(),
        lastPlayedAt: Date? = nil,
        lastPlayedTrackID: UUID? = nil,
        isPinned: Bool = false
    ) {
        self.id = id
        self.title = title
        self.isFolderBacked = isFolderBacked
        self.folderBookmarkData = folderBookmarkData
        self.folderPathDisplay = folderPathDisplay
        self.accentHex = accentHex
        self.coverImageData = coverImageData
        self.createdAt = createdAt
        self.lastPlayedAt = lastPlayedAt
        self.lastPlayedTrackID = lastPlayedTrackID
        self.isPinned = isPinned
    }

    var sortedTracks: [Track] {
        tracks.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return NaturalSort.compare(lhs.fileName, rhs.fileName)
        }
    }

    var totalDuration: TimeInterval {
        tracks.reduce(0) { $0 + $1.duration }
    }

    var totalPlayCount: Int {
        tracks.reduce(0) { $0 + $1.playCount }
    }
}
