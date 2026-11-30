import SwiftUI
import UIKit

struct FullPlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AudioPlayerService.self) private var player

    @State private var isDraggingSlider = false
    @State private var sliderValue: TimeInterval = 0
    @State private var showSleepTimer = false
    @State private var showQueue = false
    @State private var isChildLocked = false

    var body: some View {
        NavigationStack {
            ZStack {
                VStack(spacing: 24) {
                    artworkSection
                        .padding(.top, 8)

                    titleSection

                    progressSection

                    transportControls

                    secondaryControls

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 24)
                .disabled(isChildLocked)
                .blur(radius: isChildLocked ? 2 : 0)

                if isChildLocked {
                    childLockOverlay
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.headline)
                    }
                    .disabled(isChildLocked)
                }

                ToolbarItem(placement: .principal) {
                    Text(player.currentTrack?.album?.title ?? "正在熏听")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isChildLocked = true
                        }
                    } label: {
                        Image(systemName: "lock.open")
                    }
                    .disabled(isChildLocked)
                    .accessibilityLabel("儿童防误触锁")
                }
            }
            .sheet(isPresented: $showSleepTimer) {
                SleepTimerSheet()
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $showQueue) {
                QueueSheetView()
                    .presentationDetents([.medium, .large])
            }
            .onChange(of: player.currentTime) { _, newValue in
                if !isDraggingSlider {
                    sliderValue = newValue
                }
            }
            .onAppear {
                sliderValue = player.currentTime
            }
        }
    }

    // MARK: - Sections

    private var artworkSection: some View {
        Group {
            if let data = player.currentTrack?.album?.coverImageData,
               let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                let hex = player.currentTrack?.album?.accentHex ?? "F27D4F"
                let base = Color(hex: hex)
                ZStack {
                    LinearGradient(
                        colors: [base.opacity(0.8), base],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    VStack(spacing: 12) {
                        Image(systemName: "headphones")
                            .font(.system(size: 64, weight: .light))
                            .foregroundStyle(.white.opacity(0.9))
                        if let albumTitle = player.currentTrack?.album?.title {
                            Text(albumTitle)
                                .font(.headline)
                                .foregroundStyle(.white.opacity(0.95))
                                .padding(.horizontal, 16)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
            }
        }
        .frame(width: 250, height: 250)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 16, x: 0, y: 8)
    }

    private var titleSection: some View {
        VStack(spacing: 6) {
            Text(player.currentTrack?.title ?? "未选择音频")
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)

            HStack(spacing: 10) {
                if player.isDownloadingFromICloud {
                    HStack(spacing: 6) {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("正在从 iCloud 下载音频…")
                    }
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                } else {
                    if case .repeatTrackN(let total) = player.playbackMode {
                        Label(
                            "本首连播第 \(player.currentRepeatIteration) / \(total) 遍",
                            systemImage: "repeat.circle.fill"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                    } else if let count = player.currentTrack?.playCount, count > 0 {
                        Text("本首已累计听 \(count) 遍")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: 18)
        }
    }

    private var progressSection: some View {
        VStack(spacing: 6) {
            Slider(
                value: $sliderValue,
                in: 0...max(player.duration, 1),
                onEditingChanged: { editing in
                    isDraggingSlider = editing
                    if !editing {
                        player.seek(to: sliderValue)
                    }
                }
            )
            .tint(.accentColor)

            HStack {
                Text(TimeFormatter.formatTrackTime(isDraggingSlider ? sliderValue : player.currentTime))
                Spacer()
                Text(TimeFormatter.formatTrackTime(player.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var transportControls: some View {
        HStack(spacing: 22) {
            Button {
                player.skip(by: -10)
            } label: {
                Image(systemName: "gobackward.10")
                    .font(.title2)
            }
            .buttonStyle(.plain)

            Button {
                player.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.title)
            }
            .buttonStyle(.plain)

            Button {
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 68))
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)

            Button {
                player.nextTrack(userInitiated: true)
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title)
            }
            .buttonStyle(.plain)

            Button {
                player.skip(by: 10)
            } label: {
                Image(systemName: "goforward.10")
                    .font(.title2)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private var secondaryControls: some View {
        HStack {
            // Playback mode (including Repeat-N)
            Menu {
                ForEach(PlaybackMode.allPresets, id: \.self) { mode in
                    Button {
                        player.playbackMode = mode
                    } label: {
                        HStack {
                            Text(mode.displayName)
                            if player.playbackMode == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: player.playbackMode.systemImage)
                        .font(.title3)
                    Text(player.playbackMode.shortLabel)
                        .font(.caption2)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            // Playback speed
            Menu {
                ForEach(AudioPlayerService.availableRates, id: \.self) { rate in
                    Button {
                        player.playbackRate = rate
                    } label: {
                        HStack {
                            Text(String(format: "%.3gx", rate))
                            if abs(player.playbackRate - rate) < 0.01 {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                VStack(spacing: 4) {
                    Text(String(format: "%.3gx", player.playbackRate))
                        .font(.headline.monospacedDigit())
                    Text("语速")
                        .font(.caption2)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            // Sleep timer
            Button {
                showSleepTimer = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: player.sleepTimerOption == .off ? "moon" : "moon.fill")
                        .font(.title3)
                        .foregroundStyle(player.sleepTimerOption == .off ? .primary : Color.accentColor)
                    if let remaining = player.sleepTimerRemaining {
                        Text(TimeFormatter.formatTrackTime(remaining))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                    } else if player.sleepTimerOption == .endOfTrack {
                        Text("播完本首")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                    } else if player.sleepTimerOption == .endOfQueue {
                        Text("播完列表")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                    } else {
                        Text("定时")
                            .font(.caption2)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            // Queue
            Button {
                showQueue = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "list.bullet")
                        .font(.title3)
                    Text("队列(\(player.queue.count))")
                        .font(.caption2)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var childLockOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 44))
                .foregroundStyle(.white)
            Text("儿童防误触锁已开启")
                .font(.headline)
                .foregroundStyle(.white)
            Text("长按下方按钮 1.5 秒解锁")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))

            Text("长按解锁")
                .font(.headline)
                .foregroundStyle(.black)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(.white, in: Capsule())
                .onLongPressGesture(minimumDuration: 1.5) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isChildLocked = false
                    }
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.55))
        .ignoresSafeArea()
    }
}
