import SwiftData
import SwiftUI

struct TrackPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Album.createdAt, order: .reverse) private var albums: [Album]

    @Binding var selectedIDs: [UUID]

    var body: some View {
        NavigationStack {
            List {
                if albums.isEmpty {
                    Text("书架中还没有音频，请先从 iCloud 导入专辑。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(albums) { album in
                        Section {
                            ForEach(album.sortedTracks) { track in
                                let isSelected = selectedIDs.contains(track.id)
                                Button {
                                    toggle(track.id)
                                } label: {
                                    HStack {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                        Text(track.title)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                        if track.duration > 0 {
                                            Text(TimeFormatter.formatTrackTime(track.duration))
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        } header: {
                            HStack {
                                Text(album.title)
                                Spacer()
                                Button("全选本专辑") {
                                    selectAll(in: album)
                                }
                                .font(.caption)
                            }
                        }
                    }
                }
            }
            .navigationTitle("从书架选择曲目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成（\(selectedIDs.count)）") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func toggle(_ id: UUID) {
        if let idx = selectedIDs.firstIndex(of: id) {
            selectedIDs.remove(at: idx)
        } else {
            selectedIDs.append(id)
        }
    }

    private func selectAll(in album: Album) {
        for track in album.sortedTracks where !selectedIDs.contains(track.id) {
            selectedIDs.append(track.id)
        }
    }
}
