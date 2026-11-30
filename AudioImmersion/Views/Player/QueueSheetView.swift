import SwiftUI

struct QueueSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AudioPlayerService.self) private var player

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, track in
                    let isCurrent = index == player.currentIndex
                    Button {
                        player.jumpToQueueIndex(index)
                    } label: {
                        HStack(spacing: 12) {
                            if isCurrent {
                                Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 24)
                            } else {
                                Text("\(index + 1)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.body.weight(isCurrent ? .semibold : .regular))
                                    .foregroundStyle(isCurrent ? Color.accentColor : .primary)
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
            }
            .navigationTitle("当前播放队列（\(player.queue.count)）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
