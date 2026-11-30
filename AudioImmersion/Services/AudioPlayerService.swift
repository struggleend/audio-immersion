import AVFoundation
import Foundation
import MediaPlayer
import Observation
import SwiftData
import UIKit

@Observable
@MainActor
final class AudioPlayerService {
    // MARK: - Published Playback State
    private(set) var queue: [Track] = []
    private(set) var currentIndex: Int = 0
    private(set) var currentTrack: Track?
    private(set) var isPlaying: Bool = false
    private(set) var isDownloadingFromICloud: Bool = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var currentRepeatIteration: Int = 1
    var errorMessage: String?

    var playbackMode: PlaybackMode = .loopAll {
        didSet {
            currentRepeatIteration = 1
        }
    }

    var playbackRate: Float = AppPreferences.defaultSpeed {
        didSet {
            if isPlaying {
                player.rate = playbackRate
            }
            updateNowPlayingInfo()
        }
    }

    // MARK: - Sleep Timer State
    private(set) var sleepTimerOption: SleepTimerOption = .off
    private(set) var sleepTimerRemaining: TimeInterval?

    // MARK: - Private Audio Infrastructure
    private let player = AVPlayer()
    private var modelContext: ModelContext?
    private var currentAccess: ResolvedAudioAccess?
    private var timeObserverToken: Any?
    private var itemEndObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?
    private var wasPlayingBeforeInterruption: Bool = false

    // Listening duration accumulator
    private var listeningStartTimestamp: Date?
    private var lastProgressSaveTime: Date = .distantPast

    static let availableRates: [Float] = [0.75, 0.85, 1.0, 1.25, 1.5]

    init() {
        configureAudioSession()
        configureRemoteCommandCenter()
        configureObservers()
    }

    func attachModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: - Queue & Playback Control

    func play(tracks: [Track], startingAt index: Int = 0, resumeSavedPosition: Bool = true) {
        guard !tracks.isEmpty else { return }
        flushListeningSession()
        saveCurrentTrackProgress()

        queue = tracks
        currentIndex = max(0, min(index, tracks.count - 1))
        currentRepeatIteration = 1
        loadAndPlayCurrentTrack(resumeSavedPosition: resumeSavedPosition)
    }

    func playAlbum(_ album: Album, startingTrack: Track? = nil) {
        let tracks = album.sortedTracks
        guard !tracks.isEmpty else { return }

        if let target = startingTrack, let idx = tracks.firstIndex(where: { $0.id == target.id }) {
            play(tracks: tracks, startingAt: idx, resumeSavedPosition: true)
            return
        }

        if let lastID = album.lastPlayedTrackID,
           let idx = tracks.firstIndex(where: { $0.id == lastID }) {
            play(tracks: tracks, startingAt: idx, resumeSavedPosition: true)
        } else {
            play(tracks: tracks, startingAt: 0, resumeSavedPosition: true)
        }
    }

    func togglePlayPause() {
        guard currentTrack != nil else { return }
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func resume() {
        guard currentTrack != nil else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Best effort
        }
        player.volume = 1.0
        player.play()
        player.rate = playbackRate
        isPlaying = true
        listeningStartTimestamp = Date()
        updateNowPlayingInfo()
    }

    func pause() {
        flushListeningSession()
        saveCurrentTrackProgress()
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func seek(to time: TimeInterval) {
        let clamped = max(0, min(time, max(duration, 0)))
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
        currentTrack?.lastPosition = clamped
        updateNowPlayingInfo()
    }

    func skip(by delta: TimeInterval) {
        seek(to: currentTime + delta)
    }

    func nextTrack(userInitiated: Bool = true) {
        guard !queue.isEmpty else { return }
        flushListeningSession()
        saveCurrentTrackProgress()

        if currentIndex + 1 < queue.count {
            currentIndex += 1
            currentRepeatIteration = 1
            loadAndPlayCurrentTrack(resumeSavedPosition: false)
        } else if playbackMode == .loopAll || userInitiated {
            currentIndex = 0
            currentRepeatIteration = 1
            loadAndPlayCurrentTrack(resumeSavedPosition: false)
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previousTrack() {
        guard !queue.isEmpty else { return }
        if currentTime > 3.0 {
            seek(to: 0)
            return
        }
        flushListeningSession()
        saveCurrentTrackProgress()

        if currentIndex > 0 {
            currentIndex -= 1
        } else {
            currentIndex = queue.count - 1
        }
        currentRepeatIteration = 1
        loadAndPlayCurrentTrack(resumeSavedPosition: false)
    }

    func jumpToQueueIndex(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        flushListeningSession()
        saveCurrentTrackProgress()
        currentIndex = index
        currentRepeatIteration = 1
        loadAndPlayCurrentTrack(resumeSavedPosition: false)
    }

    func cyclePlaybackMode() {
        playbackMode = playbackMode.nextPreset()
    }

    // MARK: - Sleep Timer

    func setSleepTimer(_ option: SleepTimerOption) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerOption = option
        player.volume = 1.0

        switch option {
        case .off, .endOfTrack, .endOfQueue:
            sleepTimerRemaining = nil
        case .minutes(let mins):
            let totalSeconds = TimeInterval(mins * 60)
            sleepTimerRemaining = totalSeconds
            sleepTimerTask = Task { [weak self] in
                await self?.runCountdownTimer(seconds: totalSeconds)
            }
        }
    }

    private func runCountdownTimer(seconds: TimeInterval) async {
        var remaining = seconds
        while remaining > 0 {
            if Task.isCancelled { return }
            sleepTimerRemaining = remaining

            // Smooth 5-second fade-out before pausing
            if remaining <= 5.0 && isPlaying {
                let targetVolume = Float(max(0.0, remaining / 5.0))
                player.volume = targetVolume
            }

            try? await Task.sleep(nanoseconds: 500_000_000)
            remaining -= 0.5
        }

        if Task.isCancelled { return }
        pause()
        player.volume = 1.0
        sleepTimerOption = .off
        sleepTimerRemaining = nil
    }

    // MARK: - Track Loading

    private func loadAndPlayCurrentTrack(resumeSavedPosition: Bool) {
        loadTask?.cancel()
        guard queue.indices.contains(currentIndex) else { return }
        let track = queue[currentIndex]
        currentTrack = track
        errorMessage = nil

        // Release previous security-scoped access
        currentAccess?.stopAccessing()
        currentAccess = nil

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let access = try BookmarkManager.resolvePlayableURL(for: track)
                self.currentAccess = access

                self.isDownloadingFromICloud = true
                try await BookmarkManager.ensureDownloaded(url: access.audioURL)
                self.isDownloadingFromICloud = false

                if Task.isCancelled { return }

                let asset = AVURLAsset(url: access.audioURL)
                let loadedDuration = try? await asset.load(.duration)
                let secs = loadedDuration.map { CMTimeGetSeconds($0) } ?? 0
                if secs.isFinite && secs > 0 {
                    self.duration = secs
                    if track.duration <= 0 {
                        track.duration = secs
                    }
                } else {
                    self.duration = track.duration
                }

                let item = AVPlayerItem(asset: asset)
                item.audioTimePitchAlgorithm = .timeDomain
                self.player.replaceCurrentItem(with: item)
                self.observeItemEnd(item: item)

                let startPos: TimeInterval
                if resumeSavedPosition,
                   track.lastPosition > 2.0,
                   self.duration > 0,
                   track.lastPosition < self.duration - 3.0 {
                    startPos = track.lastPosition
                } else {
                    startPos = 0
                }

                if startPos > 0 {
                    let cm = CMTime(seconds: startPos, preferredTimescale: 600)
                    _ = await self.player.seek(to: cm)
                    self.currentTime = startPos
                } else {
                    self.currentTime = 0
                }

                track.lastPlayedAt = Date()
                track.album?.lastPlayedAt = Date()
                track.album?.lastPlayedTrackID = track.id
                try? self.modelContext?.save()

                self.resume()
            } catch {
                self.isDownloadingFromICloud = false
                self.isPlaying = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - End-of-Track & Repeat Logic

    private func handleTrackDidFinish() {
        flushListeningSession()

        if let track = currentTrack {
            track.playCount += 1
            track.lastPosition = 0
            track.lastPlayedAt = Date()
            try? modelContext?.save()
        }

        if sleepTimerOption == .endOfTrack {
            sleepTimerOption = .off
            sleepTimerRemaining = nil
            pause()
            seek(to: 0)
            return
        }

        switch playbackMode {
        case .loopOne:
            seek(to: 0)
            resume()

        case .repeatTrackN(let targetCount):
            if currentRepeatIteration < targetCount {
                currentRepeatIteration += 1
                seek(to: 0)
                resume()
            } else {
                currentRepeatIteration = 1
                advanceAfterTrackFinish(wrapAround: true)
            }

        case .loopAll:
            advanceAfterTrackFinish(wrapAround: true)

        case .sequential:
            advanceAfterTrackFinish(wrapAround: false)
        }
    }

    private func advanceAfterTrackFinish(wrapAround: Bool) {
        if currentIndex + 1 < queue.count {
            currentIndex += 1
            loadAndPlayCurrentTrack(resumeSavedPosition: false)
        } else {
            if sleepTimerOption == .endOfQueue {
                sleepTimerOption = .off
                sleepTimerRemaining = nil
                pause()
                seek(to: 0)
                return
            }
            if wrapAround && !queue.isEmpty {
                currentIndex = 0
                loadAndPlayCurrentTrack(resumeSavedPosition: false)
            } else {
                pause()
                seek(to: 0)
            }
        }
    }

    // MARK: - Persistence & Listening Stats

    private func saveCurrentTrackProgress() {
        guard let track = currentTrack else { return }
        track.lastPosition = currentTime
        try? modelContext?.save()
    }

    private func flushListeningSession() {
        guard let start = listeningStartTimestamp else { return }
        listeningStartTimestamp = nil
        let elapsed = Date().timeIntervalSince(start)
        guard elapsed >= 5 else { return }

        if let context = modelContext {
            let session = ListeningSession(
                date: Date(),
                durationSeconds: elapsed,
                trackID: currentTrack?.id,
                trackTitle: currentTrack?.title ?? ""
            )
            context.insert(session)
            try? context.save()
        }
    }

    // MARK: - Audio Session, Observers & Lock Screen Controls

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [])
            try session.setActive(true)
        } catch {
            errorMessage = "无法初始化音频会话：\(error.localizedDescription)"
        }
    }

    private func configureObservers() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let secs = CMTimeGetSeconds(time)
                if secs.isFinite && secs >= 0 {
                    self.currentTime = secs
                }
                if let itemDur = self.player.currentItem?.duration {
                    let durSecs = CMTimeGetSeconds(itemDur)
                    if durSecs.isFinite && durSecs > 0 {
                        self.duration = durSecs
                    }
                }
                if self.isPlaying, Date().timeIntervalSince(self.lastProgressSaveTime) >= 5 {
                    self.lastProgressSaveTime = Date()
                    self.currentTrack?.lastPosition = self.currentTime
                    try? self.modelContext?.save()
                }
                if self.isPlaying,
                   let start = self.listeningStartTimestamp,
                   Date().timeIntervalSince(start) >= 30 {
                    self.flushListeningSession()
                    self.listeningStartTimestamp = Date()
                }
            }
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let typeRaw = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
                return
            }
            let optionsRaw = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)

            Task { @MainActor [weak self] in
                guard let self else { return }
                switch type {
                case .began:
                    self.wasPlayingBeforeInterruption = self.isPlaying
                    if self.isPlaying {
                        self.pause()
                    }
                case .ended:
                    if options.contains(.shouldResume) && self.wasPlayingBeforeInterruption {
                        self.resume()
                    }
                    self.wasPlayingBeforeInterruption = false
                @unknown default:
                    break
                }
            }
        }

        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let reasonRaw = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else {
                return
            }
            if reason == .oldDeviceUnavailable {
                Task { @MainActor [weak self] in
                    self?.pause()
                }
            }
        }
    }

    private func observeItemEnd(item: AVPlayerItem) {
        if let existing = itemEndObserver {
            NotificationCenter.default.removeObserver(existing)
        }
        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleTrackDidFinish()
            }
        }
    }

    private func configureRemoteCommandCenter() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.resume() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.nextTrack(userInitiated: true) }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.previousTrack() }
            return .success
        }

        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.skip(by: -10) }
            return .success
        }

        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.skip(by: 10) }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let targetTime = posEvent.positionTime
            Task { @MainActor [weak self] in
                self?.seek(to: targetTime)
            }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyAlbumTitle: track.album?.title ?? "熏听",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0.0
        ]

        if let data = track.album?.coverImageData, let image = UIImage(data: data) {
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
