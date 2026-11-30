import Foundation

enum BookmarkError: LocalizedError {
    case bookmarkCreationFailed
    case bookmarkResolutionFailed
    case securityScopeDenied
    case fileNotFound
    case iCloudDownloadTimedOut

    var errorDescription: String? {
        switch self {
        case .bookmarkCreationFailed:
            return "无法保存文件访问书签。"
        case .bookmarkResolutionFailed:
            return "无法解析 iCloud 文件路径，请尝试重新导入。"
        case .securityScopeDenied:
            return "系统拒绝访问该 iCloud 文件，请重新授权导入。"
        case .fileNotFound:
            return "找不到音频文件，可能已在 iCloud Drive 中被移动或删除。"
        case .iCloudDownloadTimedOut:
            return "从 iCloud 下载音频超时，请检查网络连接后重试。"
        }
    }
}

struct ResolvedAudioAccess {
    let audioURL: URL
    /// The URL on which `startAccessingSecurityScopedResource()` was called (folder or file).
    let scopedURL: URL?

    func stopAccessing() {
        scopedURL?.stopAccessingSecurityScopedResource()
    }
}

enum BookmarkManager {
    static var localAudioDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("LocalAudio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func createBookmark(for url: URL) throws -> Data {
        do {
            return try url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } catch {
            throw BookmarkError.bookmarkCreationFailed
        }
    }

    static func resolveBookmark(_ data: Data) throws -> (url: URL, isStale: Bool) {
        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            return (url, isStale)
        } catch {
            throw BookmarkError.bookmarkResolutionFailed
        }
    }

    /// Resolves a `Track` to a playable URL and starts security-scoped access if needed.
    /// Caller MUST call `access.stopAccessing()` when finished with the URL.
    static func resolvePlayableURL(for track: Track) throws -> ResolvedAudioAccess {
        // 1. Check local copy first
        if track.isCopiedLocally, let localFileName = track.localFileName {
            let localURL = localAudioDirectory.appendingPathComponent(localFileName)
            if FileManager.default.fileExists(atPath: localURL.path) {
                return ResolvedAudioAccess(audioURL: localURL, scopedURL: nil)
            }
        }

        // 2. Folder-backed iCloud album
        if let album = track.album, album.isFolderBacked, let folderData = album.folderBookmarkData {
            let (folderURL, isStale) = try resolveBookmark(folderData)
            let granted = folderURL.startAccessingSecurityScopedResource()
            if isStale, granted, let refreshed = try? createBookmark(for: folderURL) {
                album.folderBookmarkData = refreshed
            }
            let relative = track.relativePath.isEmpty ? track.fileName : track.relativePath
            let fileURL = folderURL.appendingPathComponent(relative)
            return ResolvedAudioAccess(
                audioURL: fileURL,
                scopedURL: granted ? folderURL : nil
            )
        }

        // 3. Standalone file bookmark
        if let fileData = track.bookmarkData {
            let (fileURL, isStale) = try resolveBookmark(fileData)
            let granted = fileURL.startAccessingSecurityScopedResource()
            if isStale, granted, let refreshed = try? createBookmark(for: fileURL) {
                track.bookmarkData = refreshed
            }
            return ResolvedAudioAccess(
                audioURL: fileURL,
                scopedURL: granted ? fileURL : nil
            )
        }

        throw BookmarkError.fileNotFound
    }

    /// Ensures an iCloud ubiquitous file is downloaded locally before playback.
    static func ensureDownloaded(url: URL, timeoutSeconds: TimeInterval = 30) async throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            if let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]),
               let status = values.ubiquitousItemDownloadingStatus,
               status == .current {
                return
            }
        }

        // Trigger iCloud download if applicable
        if fm.isUbiquitousItem(at: url) || !fm.fileExists(atPath: url.path) {
            try? fm.startDownloadingUbiquitousItem(at: url)
        }

        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            if let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]),
               let status = values.ubiquitousItemDownloadingStatus {
                if status == .current {
                    return
                }
            } else if fm.fileExists(atPath: url.path) {
                return
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }

        if fm.fileExists(atPath: url.path) {
            return
        }
        throw BookmarkError.iCloudDownloadTimedOut
    }

    static func copyFileLocally(from sourceURL: URL, trackID: UUID) throws -> String {
        let ext = sourceURL.pathExtension.isEmpty ? "mp3" : sourceURL.pathExtension
        let fileName = "\(trackID.uuidString).\(ext)"
        let destURL = localAudioDirectory.appendingPathComponent(fileName)
        let fm = FileManager.default
        if fm.fileExists(atPath: destURL.path) {
            try fm.removeItem(at: destURL)
        }
        try fm.copyItem(at: sourceURL, to: destURL)
        return fileName
    }

    static func removeLocalCopy(fileName: String?) {
        guard let fileName else { return }
        let url = localAudioDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }

    static func localCacheSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: localAudioDirectory,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else {
            return 0
        }
        return files.reduce(0) { total, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return total + Int64(size)
        }
    }
}
