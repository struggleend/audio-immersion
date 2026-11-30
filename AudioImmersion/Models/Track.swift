import Foundation
import SwiftData

@Model
final class Track {
    @Attribute(.unique) var id: UUID
    var title: String
    var fileName: String
    /// Relative path inside the parent folder if `album?.isFolderBacked == true`.
    var relativePath: String
    /// Security-scoped bookmark for standalone imported files (non-folder-backed).
    var bookmarkData: Data?
    /// Whether a local copy was saved in the app's Documents/LocalAudio directory.
    var isCopiedLocally: Bool
    var localFileName: String?
    var duration: TimeInterval
    var sortOrder: Int
    var playCount: Int
    var lastPosition: TimeInterval
    var lastPlayedAt: Date?
    var album: Album?

    init(
        id: UUID = UUID(),
        title: String,
        fileName: String,
        relativePath: String = "",
        bookmarkData: Data? = nil,
        isCopiedLocally: Bool = false,
        localFileName: String? = nil,
        duration: TimeInterval = 0,
        sortOrder: Int = 0,
        playCount: Int = 0,
        lastPosition: TimeInterval = 0,
        lastPlayedAt: Date? = nil,
        album: Album? = nil
    ) {
        self.id = id
        self.title = title
        self.fileName = fileName
        self.relativePath = relativePath
        self.bookmarkData = bookmarkData
        self.isCopiedLocally = isCopiedLocally
        self.localFileName = localFileName
        self.duration = duration
        self.sortOrder = sortOrder
        self.playCount = playCount
        self.lastPosition = lastPosition
        self.lastPlayedAt = lastPlayedAt
        self.album = album
    }
}
