import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AlbumDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerService.self) private var player

    let album: Album

    @State private var isRefreshing = false
    @State private var showAddFiles = false
    @State private var statusMessage: String?

    private var tracks: [Track] {
        album.sortedTracks
    }

    var body: some View {
        List {
            Section {
                headerView
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                    Button {
                        player.play(tracks: tracks, startingAt: index, resumeSavedPosition: true)
                    } label: {
                        trackRow(track: track, index: index)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete(perform: deleteTracks)
            } header: {
                HStack {
                    Text("曲目列表（\(tracks.count)）")
                    Spacer()
                    if album.totalDuration > 0 {
                        Text(TimeFormatter.formatDurationSummary(album.totalDuration))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(album.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if player.currentTrack != nil {
                Color.clear.frame(height: 76)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if album.isFolderBacked {
                        Button {
                            refreshFolder()
                        } label: {
                            Label("从 iCloud 刷新目录", systemImage: "arrow.clockwise.icloud")
                        }
                    } else {
                        Button {
                            showAddFiles = true
                        } label: {
                            Label("追加 iCloud 音频", systemImage: "plus.circle")
                        }
                    }

                    Button {
                        album.isPinned.toggle()
                        try? modelContext.save()
                    } label: {
                        Label(
                            album.isPinned ? "取消置顶" : "置顶专辑",
                            systemImage: album.isPinned ? "pin.slash" : "pin"
                        )
                    }
                } label: {
                    if isRefreshing {
                        ProgressView()
                    } else {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showAddFiles,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result, !urls.isEmpty {
                isRefreshing = true
                Task {
                    defer { isRefreshing = false }
                    do {
                        _ = try await ICloudImporter.importFiles(
                            urls: urls,
                            targetAlbum: album,
                            copyLocally: AppPreferences.copyToLocalOnImport,
                            modelContext: modelContext
                        )
                    } catch {
                        statusMessage = error.localizedDescription
                    }
                }
            }
        }
        .alert("提示", isPresented: Binding(
            get: { statusMessage != nil },
            set: { if !$0 { statusMessage = nil } }
        )) {
            Button("好的", role: .cancel) { statusMessage = nil }
        } message: {
            Text(statusMessage ?? "")
        }
    }

    private var headerView: some View {
        VStack(spacing: 14) {
            HStack(spacing: 16) {
                AlbumCardView(
                    album: album,
                    isCurrentlyPlaying: player.currentTrack?.album?.id == album.id && player.isPlaying
                )
                .frame(width: 108)
                .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 8) {
                    Text(album.title)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)

                    Label(
                        album.isFolderBacked ? "iCloud 文件夹同步" : "iCloud 音频集合",
                        systemImage: album.isFolderBacked ? "icloud.fill" : "music.note"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Text("共 \(tracks.count) 首 · 累计已听 \(album.totalPlayCount) 遍")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        Button {
                            player.playAlbum(album)
                        } label: {
                            Label(
                                album.lastPlayedTrackID != nil ? "继续熏听" : "开始熏听",
                                systemImage: "play.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(tracks.isEmpty)
                    }
                }
            }
        }
    }

    private func trackRow(track: Track, index: Int) -> some View {
        let isCurrent = player.currentTrack?.id == track.id
        return HStack(spacing: 12) {
            if isCurrent {
                Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 24)
            } else {
                Text("\(index + 1)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.body.weight(isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if track.duration > 0 {
                        Text(TimeFormatter.formatTrackTime(track.duration))
                    }
                    if track.playCount > 0 {
                        Text("已听 \(track.playCount) 遍")
                    }
                    if track.isCopiedLocally {
                        Label("已离线", systemImage: "checkmark.circle.fill")
                            .labelStyle(.titleOnly)
                            .foregroundStyle(.green)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            if track.lastPosition > 3 && track.duration > 0 && track.lastPosition < track.duration - 3 {
                Text("上次 \(TimeFormatter.formatTrackTime(track.lastPosition))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }

    private func deleteTracks(at offsets: IndexSet) {
        let currentSorted = tracks
        for idx in offsets {
            let track = currentSorted[idx]
            BookmarkManager.removeLocalCopy(fileName: track.localFileName)
            modelContext.delete(track)
        }
        try? modelContext.save()
    }

    private func refreshFolder() {
        isRefreshing = true
        Task {
            defer { isRefreshing = false }
            do {
                let res = try await ICloudImporter.refreshFolderAlbum(
                    album,
                    copyLocally: AppPreferences.copyToLocalOnImport,
                    modelContext: modelContext
                )
                statusMessage = "目录已刷新：新增 \(res.added) 首，移除 \(res.removed) 首。"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}
