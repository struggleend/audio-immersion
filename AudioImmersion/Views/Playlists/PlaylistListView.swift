import SwiftData
import SwiftUI

struct PlaylistListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudioPlayerService.self) private var player
    @Query(sort: \Playlist.createdAt, order: .reverse) private var playlists: [Playlist]
    @Query private var allTracks: [Track]

    @State private var showCreateAlert = false
    @State private var newTitle = ""
    @State private var newSubtitle = ""

    private var trackLookup: [UUID: Track] {
        Dictionary(uniqueKeysWithValues: allTracks.map { ($0.id, $0) })
    }

    var body: some View {
        NavigationStack {
            Group {
                if playlists.isEmpty {
                    emptyView
                } else {
                    List {
                        ForEach(playlists) { playlist in
                            let resolved = playlist.trackIDs.compactMap { trackLookup[$0] }
                            NavigationLink {
                                PlaylistDetailView(playlist: playlist)
                            } label: {
                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(Color.accentColor.opacity(0.15))
                                        Image(systemName: "music.note.list")
                                            .font(.title3)
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    .frame(width: 48, height: 48)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(playlist.title)
                                            .font(.headline)
                                        HStack(spacing: 6) {
                                            Text("\(resolved.count) 首曲目")
                                            if !playlist.subtitle.isEmpty {
                                                Text("· \(playlist.subtitle)")
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    }

                                    Spacer()

                                    if !resolved.isEmpty {
                                        Button {
                                            player.play(tracks: resolved, startingAt: 0, resumeSavedPosition: false)
                                        } label: {
                                            Image(systemName: "play.circle.fill")
                                                .font(.title2)
                                                .foregroundStyle(Color.accentColor)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .onDelete(perform: deletePlaylists)
                    }
                    .listStyle(.insetGrouped)
                    .safeAreaInset(edge: .bottom) {
                        if player.currentTrack != nil {
                            Color.clear.frame(height: 76)
                        }
                    }
                }
            }
            .navigationTitle("熏听歌单")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newTitle = ""
                        newSubtitle = ""
                        showCreateAlert = true
                    } label: {
                        Label("新建歌单", systemImage: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .alert("新建熏听歌单", isPresented: $showCreateAlert) {
                TextField("例如：晨起磨耳朵 / 睡前故事", text: $newTitle)
                TextField("备注（可选）", text: $newSubtitle)
                Button("创建") {
                    let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    let playlist = Playlist(
                        title: trimmed,
                        subtitle: newSubtitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                    modelContext.insert(playlist)
                    try? modelContext.save()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor.opacity(0.85))
            Text("还没有自定义歌单")
                .font(.headline)
            Text("可以按场景创建「晨起熏听」「通勤路上」「睡前故事」歌单，把不同专辑里的曲目组合起来连播。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Button {
                newTitle = ""
                newSubtitle = ""
                showCreateAlert = true
            } label: {
                Label("新建熏听歌单", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func deletePlaylists(at offsets: IndexSet) {
        for idx in offsets {
            modelContext.delete(playlists[idx])
        }
        try? modelContext.save()
    }
}
