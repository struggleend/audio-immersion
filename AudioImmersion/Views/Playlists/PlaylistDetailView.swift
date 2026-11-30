import SwiftData
import SwiftUI

struct PlaylistDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerService.self) private var player
    @Query private var allTracks: [Track]

    let playlist: Playlist

    @State private var showTrackPicker = false

    private var resolvedTracks: [Track] {
        let map = Dictionary(uniqueKeysWithValues: allTracks.map { ($0.id, $0) })
        return playlist.trackIDs.compactMap { map[$0] }
    }

    var body: some View {
        List {
            if !resolvedTracks.isEmpty {
                Section {
                    Button {
                        player.play(tracks: resolvedTracks, startingAt: 0, resumeSavedPosition: false)
                    } label: {
                        Label("播放全部（\(resolvedTracks.count) 首）", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                }
            }

            Section("歌单曲目") {
                if resolvedTracks.isEmpty {
                    Text("点击右上角“+”从书架添加音频曲目")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(resolvedTracks.enumerated()), id: \.element.id) { index, track in
                        Button {
                            player.play(tracks: resolvedTracks, startingAt: index, resumeSavedPosition: false)
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title)
                                        .font(.body)
                                        .foregroundStyle(player.currentTrack?.id == track.id ? Color.accentColor : .primary)
                                        .lineLimit(1)
                                    Text(track.album?.title ?? "")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if track.duration > 0 {
                                    Text(TimeFormatter.formatTrackTime(track.duration))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: removeTracks)
                    .onMove(perform: moveTracks)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(playlist.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if player.currentTrack != nil {
                Color.clear.frame(height: 76)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    EditButton()
                    Button {
                        showTrackPicker = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showTrackPicker) {
            TrackPickerView(selectedIDs: Binding(
                get: { playlist.trackIDs },
                set: { newIDs in
                    playlist.trackIDs = newIDs
                    try? modelContext.save()
                }
            ))
        }
    }

    private func removeTracks(at offsets: IndexSet) {
        let validIDs = resolvedTracks.map(\.id)
        var updated = validIDs
        updated.remove(atOffsets: offsets)
        playlist.trackIDs = updated
        try? modelContext.save()
    }

    private func moveTracks(from source: IndexSet, to destination: Int) {
        var updated = resolvedTracks.map(\.id)
        updated.move(fromOffsets: source, toOffset: destination)
        playlist.trackIDs = updated
        try? modelContext.save()
    }
}
