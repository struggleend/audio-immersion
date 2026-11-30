import SwiftUI
import UIKit

struct MiniPlayerBar: View {
    @Environment(AudioPlayerService.self) private var player
    let onTap: () -> Void

    var body: some View {
        if let track = player.currentTrack {
            HStack(spacing: 12) {
                thumbnail(for: track)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        if player.isDownloadingFromICloud {
                            Text("正在从 iCloud 下载…")
                                .foregroundStyle(Color.accentColor)
                        } else {
                            Text(track.album?.title ?? "熏听")
                                .foregroundStyle(.secondary)
                            if case .repeatTrackN(let total) = player.playbackMode {
                                Text("· 第\(player.currentRepeatIteration)/\(total)遍")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .font(.caption)
                    .lineLimit(1)
                }

                Spacer()

                if player.isDownloadingFromICloud {
                    ProgressView()
                        .padding(.trailing, 8)
                } else {
                    Button {
                        player.togglePlayPause()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)

                    Button {
                        player.nextTrack(userInitiated: true)
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.body)
                            .frame(width: 32, height: 36)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)
            .contentShape(Rectangle())
            .onTapGesture {
                onTap()
            }
        }
    }

    @ViewBuilder
    private func thumbnail(for track: Track) -> some View {
        if let data = track.album?.coverImageData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            let color = Color(hex: track.album?.accentHex ?? "F27D4F")
            ZStack {
                color
                Image(systemName: "headphones")
                    .foregroundStyle(.white)
            }
        }
    }
}
