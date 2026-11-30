import AVFoundation
import Foundation
import SwiftData
import SwiftUI

enum ImportError: LocalizedError {
    case noAudioFilesFound
    case accessDenied
    case missingFolderBookmark

    var errorDescription: String? {
        switch self {
        case .noAudioFilesFound:
            return "所选位置未找到支持的音频文件（支持 mp3、m4a、wav、aac、flac）。"
        case .accessDenied:
            return "无法获取所选 iCloud 文件夹的读取权限。"
        case .missingFolderBookmark:
            return "该专辑未关联 iCloud 文件夹，无法刷新。"
        }
    }
}

struct ICloudImporter {
    static let supportedExtensions: Set<String> = [
        "mp3", "m4a", "wav", "aac", "flac", "caf", "aiff", "aif"
    ]

    static func isSupportedAudio(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    /// Imports an iCloud folder as a new `Album`, recursively scanning all audio files inside.
    @MainActor
    static func importFolder(
        url folderURL: URL,
        copyLocally: Bool,
        modelContext: ModelContext
    ) async throws -> Album {
        let granted = folderURL.startAccessingSecurityScopedResource()
        guard granted else { throw ImportError.accessDenied }
        defer { folderURL.stopAccessingSecurityScopedResource() }

        let folderBookmark = try BookmarkManager.createBookmark(for: folderURL)
        let audioURLs = scanAudioFiles(in: folderURL)
        guard !audioURLs.isEmpty else { throw ImportError.noAudioFilesFound }

        let palette = Color.albumPaletteHexes
        let colorHex = palette[abs(folderURL.lastPathComponent.hashValue) % palette.count]

        let album = Album(
            title: folderURL.lastPathComponent,
            isFolderBacked: true,
            folderBookmarkData: folderBookmark,
            folderPathDisplay: folderURL.lastPathComponent,
            accentHex: colorHex
        )
        modelContext.insert(album)

        var coverData: Data?
        let basePath = folderURL.standardizedFileURL.path

        for (index, fileURL) in audioURLs.enumerated() {
            let trackID = UUID()
            let fullPath = fileURL.standardizedFileURL.path
            var relative = fullPath
            if fullPath.hasPrefix(basePath) {
                relative = String(fullPath.dropFirst(basePath.count))
                if relative.hasPrefix("/") {
                    relative.removeFirst()
                }
            } else {
                relative = fileURL.lastPathComponent
            }

            var localFileName: String?
            var isCopied = false
            if copyLocally {
                try? await BookmarkManager.ensureDownloaded(url: fileURL, timeoutSeconds: 15)
                if let copied = try? BookmarkManager.copyFileLocally(from: fileURL, trackID: trackID) {
                    localFileName = copied
                    isCopied = true
                }
            }

            let meta = await loadMetadataIfLocal(url: fileURL)
            if coverData == nil, let art = meta.artworkData {
                coverData = art
            }

            let cleanTitle = meta.title ?? fileURL.deletingPathExtension().lastPathComponent
            let track = Track(
                id: trackID,
                title: cleanTitle,
                fileName: fileURL.lastPathComponent,
                relativePath: relative,
                bookmarkData: nil,
                isCopiedLocally: isCopied,
                localFileName: localFileName,
                duration: meta.duration,
                sortOrder: index,
                album: album
            )
            modelContext.insert(track)
            album.tracks.append(track)
        }

        album.coverImageData = coverData
        try modelContext.save()
        return album
    }

    /// Imports one or more standalone audio files from iCloud into a new or existing `Album`.
    @MainActor
    static func importFiles(
        urls: [URL],
        targetAlbum: Album? = nil,
        albumTitle: String? = nil,
        copyLocally: Bool,
        modelContext: ModelContext
    ) async throws -> Album {
        let validURLs = urls
            .filter { isSupportedAudio($0) }
            .sorted { NaturalSort.compare($0.lastPathComponent, $1.lastPathComponent) }
        guard !validURLs.isEmpty else { throw ImportError.noAudioFilesFound }

        let album: Album
        if let existing = targetAlbum {
            album = existing
        } else {
            let defaultTitle: String
            if let custom = albumTitle, !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                defaultTitle = custom
            } else if validURLs.count == 1 {
                defaultTitle = validURLs[0].deletingPathExtension().lastPathComponent
            } else {
                defaultTitle = validURLs[0].deletingLastPathComponent().lastPathComponent
            }
            let palette = Color.albumPaletteHexes
            let colorHex = palette[abs(defaultTitle.hashValue) % palette.count]
            album = Album(
                title: defaultTitle.isEmpty ? "iCloud 熏听专辑" : defaultTitle,
                isFolderBacked: false,
                accentHex: colorHex
            )
            modelContext.insert(album)
        }

        let startOrder = (album.tracks.map(\.sortOrder).max() ?? -1) + 1
        var coverData = album.coverImageData

        for (offset, fileURL) in validURLs.enumerated() {
            let granted = fileURL.startAccessingSecurityScopedResource()
            defer {
                if granted { fileURL.stopAccessingSecurityScopedResource() }
            }

            let trackID = UUID()
            let bookmark = try? BookmarkManager.createBookmark(for: fileURL)

            var localFileName: String?
            var isCopied = false
            if copyLocally {
                try? await BookmarkManager.ensureDownloaded(url: fileURL, timeoutSeconds: 15)
                if let copied = try? BookmarkManager.copyFileLocally(from: fileURL, trackID: trackID) {
                    localFileName = copied
                    isCopied = true
                }
            }

            let meta = await loadMetadataIfLocal(url: fileURL)
            if coverData == nil, let art = meta.artworkData {
                coverData = art
            }

            let cleanTitle = meta.title ?? fileURL.deletingPathExtension().lastPathComponent
            let track = Track(
                id: trackID,
                title: cleanTitle,
                fileName: fileURL.lastPathComponent,
                relativePath: fileURL.lastPathComponent,
                bookmarkData: bookmark,
                isCopiedLocally: isCopied,
                localFileName: localFileName,
                duration: meta.duration,
                sortOrder: startOrder + offset,
                album: album
            )
            modelContext.insert(track)
            album.tracks.append(track)
        }

        album.coverImageData = coverData
        try modelContext.save()
        return album
    }

    /// Incrementally refreshes a folder-backed album, adding new files and pruning deleted ones
    /// while preserving existing tracks' play counts and playback positions.
    @MainActor
    static func refreshFolderAlbum(
        _ album: Album,
        copyLocally: Bool,
        modelContext: ModelContext
    ) async throws -> (added: Int, removed: Int) {
        guard album.isFolderBacked, let folderData = album.folderBookmarkData else {
            throw ImportError.missingFolderBookmark
        }

        let (folderURL, isStale) = try BookmarkManager.resolveBookmark(folderData)
        let granted = folderURL.startAccessingSecurityScopedResource()
        guard granted else { throw ImportError.accessDenied }
        defer { folderURL.stopAccessingSecurityScopedResource() }

        if isStale, let refreshed = try? BookmarkManager.createBookmark(for: folderURL) {
            album.folderBookmarkData = refreshed
        }

        let audioURLs = scanAudioFiles(in: folderURL)
        let basePath = folderURL.standardizedFileURL.path

        var discoveredMap: [String: URL] = [:]
        var orderedRelatives: [String] = []
        for fileURL in audioURLs {
            let fullPath = fileURL.standardizedFileURL.path
            var relative = fullPath
            if fullPath.hasPrefix(basePath) {
                relative = String(fullPath.dropFirst(basePath.count))
                if relative.hasPrefix("/") { relative.removeFirst() }
            } else {
                relative = fileURL.lastPathComponent
            }
            discoveredMap[relative] = fileURL
            orderedRelatives.append(relative)
        }

        let existingByRelative = Dictionary(
            uniqueKeysWithValues: album.tracks.map { ($0.relativePath, $0) }
        )

        var removedCount = 0
        for track in album.tracks where discoveredMap[track.relativePath] == nil {
            BookmarkManager.removeLocalCopy(fileName: track.localFileName)
            modelContext.delete(track)
            removedCount += 1
        }
        album.tracks.removeAll { discoveredMap[$0.relativePath] == nil }

        var addedCount = 0
        for (index, relative) in orderedRelatives.enumerated() {
            if let existing = existingByRelative[relative] {
                existing.sortOrder = index
            } else if let fileURL = discoveredMap[relative] {
                let trackID = UUID()
                var localFileName: String?
                var isCopied = false
                if copyLocally {
                    try? await BookmarkManager.ensureDownloaded(url: fileURL, timeoutSeconds: 15)
                    if let copied = try? BookmarkManager.copyFileLocally(from: fileURL, trackID: trackID) {
                        localFileName = copied
                        isCopied = true
                    }
                }
                let meta = await loadMetadataIfLocal(url: fileURL)
                let cleanTitle = meta.title ?? fileURL.deletingPathExtension().lastPathComponent
                let newTrack = Track(
                    id: trackID,
                    title: cleanTitle,
                    fileName: fileURL.lastPathComponent,
                    relativePath: relative,
                    isCopiedLocally: isCopied,
                    localFileName: localFileName,
                    duration: meta.duration,
                    sortOrder: index,
                    album: album
                )
                modelContext.insert(newTrack)
                album.tracks.append(newTrack)
                addedCount += 1
            }
        }

        try modelContext.save()
        return (addedCount, removedCount)
    }

    static func deleteAlbum(_ album: Album, modelContext: ModelContext) {
        for track in album.tracks {
            BookmarkManager.removeLocalCopy(fileName: track.localFileName)
        }
        modelContext.delete(album)
        try? modelContext.save()
    }

    // MARK: - Helpers

    private static func scanAudioFiles(in folderURL: URL) -> [URL] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var found: [URL] = []
        for case let fileURL as URL in enumerator {
            if isSupportedAudio(fileURL) {
                found.append(fileURL)
            }
        }

        return found.sorted { NaturalSort.compare($0.lastPathComponent, $1.lastPathComponent) }
    }

    private struct AudioMetadata {
        var title: String?
        var duration: TimeInterval
        var artworkData: Data?
    }

    private static func loadMetadataIfLocal(url: URL) async -> AudioMetadata {
        // Avoid blocking import by downloading huge cloud files just for metadata.
        if let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]),
           let status = values.ubiquitousItemDownloadingStatus,
           status != .current {
            return AudioMetadata(title: nil, duration: 0, artworkData: nil)
        }

        let asset = AVURLAsset(url: url)
        var duration: TimeInterval = 0
        var title: String?
        var artworkData: Data?

        if let cmDuration = try? await asset.load(.duration) {
            let secs = CMTimeGetSeconds(cmDuration)
            if secs.isFinite && secs > 0 {
                duration = secs
            }
        }

        if let commonMetadata = try? await asset.load(.commonMetadata) {
            for item in commonMetadata {
                if item.commonKey == .commonKeyTitle,
                   let value = try? await item.load(.stringValue),
                   !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    title = value
                } else if item.commonKey == .commonKeyArtwork,
                          let data = try? await item.load(.dataValue) {
                    artworkData = data
                }
            }
        }

        return AudioMetadata(title: title, duration: duration, artworkData: artworkData)
    }
}
