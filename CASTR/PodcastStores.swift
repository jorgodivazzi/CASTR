import AVFoundation
import BackgroundTasks
import Combine
import CryptoKit
import Foundation
import MediaPlayer
import UIKit
import UserNotifications

@MainActor
final class PodcastLibraryStore: ObservableObject {
    @Published private(set) var podcasts: [Podcast] = []
    private let storageKey = "castr.saved-podcasts"

    init() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Podcast].self, from: data) else { return }
        podcasts = decoded
    }

    func contains(_ podcast: Podcast) -> Bool {
        podcasts.contains(where: {
            $0.id == podcast.id || (podcast.feedURL != nil && $0.feedURL == podcast.feedURL)
        })
    }

    func toggle(_ podcast: Podcast) {
        if contains(podcast) {
            remove(podcast)
        } else {
            add(podcast)
        }
    }

    func add(_ podcast: Podcast) {
        guard !contains(podcast) else { return }
        podcasts.insert(podcast, at: 0)
        persist()
    }

    func remove(_ podcast: Podcast) {
        podcasts.removeAll {
            $0.id == podcast.id || (podcast.feedURL != nil && $0.feedURL == podcast.feedURL)
        }
        persist()
    }

    func removeAll() {
        podcasts.removeAll()
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(podcasts) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}

@MainActor
final class PodcastEpisodeNotifications {
    static let shared = PodcastEpisodeNotifications()
    static let enabledPreferenceKey = "castr.notifications.newEpisodesEnabled"

    private static let markersKey = "castr.notifications.latestEpisodeByFeed"
    private static let backgroundTaskIdentifier = "com.jorgodivazzi.castr.episode-refresh"
    private static let notificationIdentifierPrefix = "castr.new-episode."
    private static let alternateWordingKey = "castr.notifications.alternateWording"
    private let refreshInterval: TimeInterval = 6 * 60 * 60
    private var didRegisterBackgroundRefresh = false
    private var notificationGeneration: UInt = 0
    private var refreshTask: Task<Void, Never>?

    private init() {}

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.enabledPreferenceKey)
    }

    func registerBackgroundRefresh() {
        guard !didRegisterBackgroundRefresh else { return }
        didRegisterBackgroundRefresh = true

        let didRegister = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.backgroundTaskIdentifier,
            using: nil
        ) { [weak self] task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor [weak self] in
                guard let self else {
                    refreshTask.setTaskCompleted(success: false)
                    return
                }
                await self.handleBackgroundRefresh(refreshTask)
            }
        }

        if !didRegister {
            didRegisterBackgroundRefresh = false
        } else if isEnabled {
            scheduleNextBackgroundRefresh()
        }
    }

    func enable() async -> Bool {
        let generation = notificationGeneration
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let isAuthorized: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            isAuthorized = true
        case .notDetermined, .denied:
            isAuthorized = (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        @unknown default:
            isAuthorized = false
        }
        guard isAuthorized, generation == notificationGeneration, !Task.isCancelled else { return false }

        UserDefaults.standard.set(true, forKey: Self.enabledPreferenceKey)
        UserDefaults.standard.removeObject(forKey: Self.markersKey)
        scheduleNextBackgroundRefresh()

        // Seed the local episode markers now so enabling alerts never produces a backlog.
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            _ = await self?.refreshSubscribedFeeds()
        }
        return true
    }

    func disable() {
        notificationGeneration &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        UserDefaults.standard.set(false, forKey: Self.enabledPreferenceKey)
        UserDefaults.standard.removeObject(forKey: Self.markersKey)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.backgroundTaskIdentifier)

        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let identifiers = requests
                .map(\.identifier)
                .filter { $0.hasPrefix(Self.notificationIdentifierPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
        }
    }

    func clearForFullReset() {
        disable()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    func scheduleNextBackgroundRefresh() {
        guard isEnabled else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.backgroundTaskIdentifier)
            return
        }

        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: refreshInterval)
        try? BGTaskScheduler.shared.submit(request)
    }

    func recordFetchedEpisodes(for podcast: Podcast, episodes: [PodcastEpisode]) async {
        guard isEnabled, !Task.isCancelled, let feedURL = podcast.feedURL,
              CASTRServices.shared.library.contains(podcast) else { return }
        let generation = notificationGeneration
        let currentEpisodes = episodes
            .filter { !$0.isTrailer }
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        guard let newestEpisode = currentEpisodes.first else { return }

        let feedKey = feedURL.absoluteString
        var markers = UserDefaults.standard.dictionary(forKey: Self.markersKey) as? [String: String] ?? [:]
        guard let previousEpisodeID = markers[feedKey] else {
            markers[feedKey] = newestEpisode.id
            UserDefaults.standard.set(markers, forKey: Self.markersKey)
            return
        }
        guard previousEpisodeID != newestEpisode.id else { return }

        markers[feedKey] = newestEpisode.id
        UserDefaults.standard.set(markers, forKey: Self.markersKey)

        // When the app is open, the new episode is already visible in its feed list.
        guard UIApplication.shared.applicationState != .active else { return }

        let content = UNMutableNotificationContent()
        content.title = podcast.title
        let useSharedWording = UserDefaults.standard.bool(forKey: Self.alternateWordingKey)
        content.body = useSharedWording
            ? "Hat eine neue Folge geteilt."
            : "Hat eine neue Folge veröffentlicht."
        UserDefaults.standard.set(!useSharedWording, forKey: Self.alternateWordingKey)
        content.sound = .default
        let feedDigest = Self.digest(feedKey)
        content.threadIdentifier = feedDigest
        let request = UNNotificationRequest(
            identifier: "\(Self.notificationIdentifierPrefix)\(feedDigest)-\(Self.digest(newestEpisode.id))",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )
        let center = UNUserNotificationCenter.current()
        try? await center.add(request)
        // A reset or unsubscribe may occur while the notification center is adding the request.
        if generation != notificationGeneration || !isEnabled || !CASTRServices.shared.library.contains(podcast) {
            center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
            center.removeDeliveredNotifications(withIdentifiers: [request.identifier])
        }
    }

    private func handleBackgroundRefresh(_ task: BGAppRefreshTask) async {
        scheduleNextBackgroundRefresh()
        refreshTask?.cancel()
        let operation = Task { @MainActor [weak self] in
            let succeeded = await self?.refreshSubscribedFeeds() ?? false
            task.setTaskCompleted(success: succeeded)
        }
        refreshTask = operation
        task.expirationHandler = { operation.cancel() }
    }

    private func refreshSubscribedFeeds() async -> Bool {
        guard isEnabled else { return false }
        let podcasts = CASTRServices.shared.library.podcasts
        guard !podcasts.isEmpty else { return true }

        var succeeded = false
        let maximumConcurrentFeeds = min(4, podcasts.count)
        await withTaskGroup(of: (Podcast, [PodcastEpisode]?).self) { group in
            var nextIndex = 0
            while nextIndex < maximumConcurrentFeeds {
                let podcast = podcasts[nextIndex]
                group.addTask {
                    do { return (podcast, try await PodcastCatalog().episodes(for: podcast)) }
                    catch { return (podcast, nil) }
                }
                nextIndex += 1
            }

            while let (podcast, episodes) = await group.next() {
                guard !Task.isCancelled, isEnabled else {
                    group.cancelAll()
                    return
                }
                if let episodes {
                    await recordFetchedEpisodes(for: podcast, episodes: episodes)
                    succeeded = true
                }
                if nextIndex < podcasts.count {
                    let podcast = podcasts[nextIndex]
                    group.addTask {
                        do { return (podcast, try await PodcastCatalog().episodes(for: podcast)) }
                        catch { return (podcast, nil) }
                    }
                    nextIndex += 1
                }
            }
        }
        return succeeded
    }

    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .prefix(12)
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

@MainActor
final class PodcastPlaybackStore: ObservableObject {
    @Published private(set) var currentEpisode: PodcastEpisode?
    @Published private(set) var isPlaying = false
    @Published private(set) var isBuffering = false
    @Published private(set) var shouldShowConnectingOrb = false
    @Published private(set) var isConnectionInterrupted = false
    @Published private(set) var connectionNoticeVersion = 0
    @Published private(set) var playbackHasFailed = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var queue: [PodcastEpisode] = []
    @Published private(set) var playbackSpeed: Double = 1
    @Published private(set) var skipInterval = 15
    @Published private(set) var sleepTimerActive = false
    @Published private(set) var chapterSleepTimerActive = false
    @Published private(set) var stopAfterCurrentEpisode = false
    @Published private(set) var playedEpisodeIDs: Set<String> = []
    @Published private(set) var completedEpisodeIDs: Set<String> = []
    @Published private(set) var recentEpisodes: [PodcastEpisode] = []
    @Published private(set) var isReturningAfterBreak = false
    @Published private var showSkipSettings: [String: ShowSkipSettings] = [:]

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var completionObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var shouldResumeAfterInterruption = false
    // User intent is separate from AVPlayer's transient paused/buffering status.
    private var wantsPlayback = false
    private var playbackRequestGeneration: UInt = 0
    private var playerTimeControlObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var longBufferingTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var currentArtwork: UIImage?
    private var remoteCommandTargets: [(MPRemoteCommand, Any)] = []
    private let playbackStateKey = "castr.last-playback-state"
    private let queueStateKey = "castr.playback-queue"
    private let defaultSpeedKey = "castr.default-playback-speed"
    private let skipIntervalKey = "castr.skip-interval"
    private let showSpeedsKey = "castr.show-playback-speeds"
    private let episodeProgressKey = "castr.episode-progress"
    private let playedEpisodesKey = "castr.played-episodes"
    private let completedEpisodesKey = "castr.completed-episodes"
    private let recentEpisodesKey = "castr.recent-episodes"
    private let dismissedResumeEpisodeKey = "castr.dismissed-resume-episode"
    private let lastAppOpenedAtKey = "castr.last-app-opened-at"
    private let showSkipSettingsKey = "castr.show-skip-settings"
    private var lastPersistedPosition: Double = -5
    private var isRestoringPlaybackPosition = false
    private var showSpeeds: [String: Double] = [:]
    private var defaultPlaybackSpeed: Double = 1
    private var episodeProgress: [String: EpisodeProgress] = [:]
    @Published private(set) var dismissedResumeEpisodeID: String?
    private var hasSkippedOutroForCurrentEpisode = false
    private var previewStopPosition: (episodeID: String, position: Double)?
    @Published private var currentChapters: [PodcastChapter] = []
    private var chapterSleepTarget: (episodeID: String, time: Double)?
    var defaultSpeed: Double { defaultPlaybackSpeed }
    var effectiveDuration: Double {
        if duration.isFinite, duration > 0 { return duration }
        guard let episodeDuration = currentEpisode?.durationSeconds,
              episodeDuration.isFinite, episodeDuration > 0 else { return 0 }
        return episodeDuration
    }

    init() {
        configureRemoteCommands()
        observeAudioSession()
        defaultPlaybackSpeed = Self.validSpeed(UserDefaults.standard.double(forKey: defaultSpeedKey))
        let storedSkipInterval = UserDefaults.standard.integer(forKey: skipIntervalKey)
        skipInterval = Self.skipIntervalOptions.contains(storedSkipInterval) ? storedSkipInterval : 15
        let needsPlayedStatusMigration = UserDefaults.standard.object(forKey: playedEpisodesKey) == nil
        dismissedResumeEpisodeID = UserDefaults.standard.string(forKey: dismissedResumeEpisodeKey)
        if let data = UserDefaults.standard.data(forKey: queueStateKey),
           let decoded = try? JSONDecoder().decode([PodcastEpisode].self, from: data) {
            queue = decoded
        }
        if let savedSpeeds = UserDefaults.standard.dictionary(forKey: showSpeedsKey) as? [String: Double] {
            showSpeeds = savedSpeeds
        }
        if let data = UserDefaults.standard.data(forKey: showSkipSettingsKey),
           let saved = try? JSONDecoder().decode([String: ShowSkipSettings].self, from: data) {
            showSkipSettings = saved
        }
        if let data = UserDefaults.standard.data(forKey: episodeProgressKey),
           let saved = try? JSONDecoder().decode([String: EpisodeProgress].self, from: data) {
            episodeProgress = saved
        }
        playedEpisodeIDs = Set(UserDefaults.standard.stringArray(forKey: playedEpisodesKey) ?? [])
        completedEpisodeIDs = Set(UserDefaults.standard.stringArray(forKey: completedEpisodesKey) ?? [])
        if let data = UserDefaults.standard.data(forKey: recentEpisodesKey),
           let saved = try? JSONDecoder().decode([PodcastEpisode].self, from: data) {
            recentEpisodes = Array(saved.filter { episode in
                guard let audioURL = episode.audioURL else { return false }
                return !audioURL.isFileURL || FileManager.default.fileExists(atPath: audioURL.path)
            }.prefix(20))
        }
        if let data = UserDefaults.standard.data(forKey: playbackStateKey),
           let state = try? JSONDecoder().decode(PlaybackState.self, from: data),
           let url = state.episode.audioURL,
           !url.isFileURL || FileManager.default.fileExists(atPath: url.path) {
            currentEpisode = state.episode
            progress = episodeProgress[state.episode.id]?.position ?? state.progress
            duration = episodeProgress[state.episode.id]?.duration ?? state.duration
            playbackSpeed = speed(for: state.episode)
            lastPersistedPosition = state.progress
            if needsPlayedStatusMigration, progress > 0 {
                playedEpisodeIDs.insert(state.episode.id)
                UserDefaults.standard.set(Array(playedEpisodeIDs), forKey: playedEpisodesKey)
            }
            if duration > 0, progress >= duration - 1 {
                completedEpisodeIDs.insert(state.episode.id)
                UserDefaults.standard.set(Array(completedEpisodeIDs), forKey: completedEpisodesKey)
            }
        }
        completionObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor in
                guard let self,
                      let finishedItem = notification.object as? AVPlayerItem,
                      finishedItem === self.player.currentItem else { return }
                self.playNextOrPause()
            }
        }
        playerTimeControlObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.handlePlayerTimeControlChange()
            }
        }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            Task { @MainActor in
                guard self.currentEpisode != nil, self.player.currentItem != nil else { return }
                // Read the current player on the main actor; an enqueued callback can belong to an old item.
                let currentTime = self.player.currentTime().seconds
                if !self.isRestoringPlaybackPosition, currentTime.isFinite {
                    self.progress = max(0, currentTime)
                }
                let itemDuration = self.player.currentItem?.duration.seconds ?? 0
                if itemDuration.isFinite && itemDuration > 0 {
                    self.duration = itemDuration
                } else if self.duration <= 0 {
                    self.duration = self.currentEpisode?.durationSeconds ?? 0
                }
                self.updateNowPlayingTiming()
                if self.stopPreviewIfNeeded() { return }
                if self.stopAtChapterEndIfNeeded() { return }
                self.skipConfiguredOutroIfNeeded()
                if abs(self.progress - self.lastPersistedPosition) >= 5 { self.savePlaybackState() }
            }
        }
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let completionObserver { NotificationCenter.default.removeObserver(completionObserver) }
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        if let routeChangeObserver { NotificationCenter.default.removeObserver(routeChangeObserver) }
        remoteCommandTargets.forEach { command, target in command.removeTarget(target) }
        artworkTask?.cancel()
        playerTimeControlObservation?.invalidate()
        itemStatusObservation?.invalidate()
        sleepTimerTask?.cancel()
        longBufferingTask?.cancel()
    }

    func play(_ episode: PodcastEpisode) {
        guard let audioURL = episode.audioURL else { return }
        guard activateAudioSession() else { return }
        wantsPlayback = true
        shouldResumeAfterInterruption = false
        playbackRequestGeneration &+= 1
        clearDismissedResumeEpisode()
        isReturningAfterBreak = false
        recordRecentlyPlayed(episode)
        previewStopPosition = nil
        let isSameEpisode = currentEpisode?.id == episode.id
        let currentAudioURL = (player.currentItem?.asset as? AVURLAsset)?.url
        let shouldSwitchSource = isSameEpisode && player.currentItem != nil && currentAudioURL != audioURL
        let reachedEnd = duration > 0 && progress >= duration - 1
        let isRestartingCompletedEpisode = completedEpisodeIDs.contains(episode.id) || (isSameEpisode && reachedEnd)
        let restoring = isSameEpisode && (player.currentItem == nil || shouldSwitchSource) && !isRestartingCompletedEpisode
        if !isSameEpisode || player.currentItem == nil || isRestartingCompletedEpisode || shouldSwitchSource {
            if currentEpisode?.id != episode.id { savePlaybackState() }
            if let target = chapterSleepTarget, target.episodeID != episode.id {
                cancelChapterSleepTimer()
            }
            let asset = AVURLAsset(url: audioURL, options: [
                "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "CASTR/1.0", "Accept-Language": "en"]
            ])
            resetPlaybackLoadState()
            playbackHasFailed = false
            let item = AVPlayerItem(asset: asset)
            player.replaceCurrentItem(with: item)
            observePlaybackItem(item)
            currentEpisode = episode
            currentChapters = episode.inlineChapters.isEmpty
                ? PodcastTimestampParser.chapters(in: episode.summary)
                : episode.inlineChapters
            playbackSpeed = speed(for: episode)
            hasSkippedOutroForCurrentEpisode = false
            if completedEpisodeIDs.remove(episode.id) != nil {
                UserDefaults.standard.set(Array(completedEpisodeIDs), forKey: completedEpisodesKey)
            }
            if !restoring {
                progress = isRestartingCompletedEpisode ? 0 : (episodeProgress[episode.id]?.position ?? 0)
                let savedDuration = episodeProgress[episode.id]?.duration ?? 0
                duration = savedDuration.isFinite && savedDuration > 0
                    ? savedDuration
                    : (episode.durationSeconds ?? 0)
            }
            if progress <= 0 {
                progress = Double(introSkipSeconds(for: episode))
            }
            currentArtwork = nil
            publishNowPlaying(episode, artwork: nil)
            loadArtwork(for: episode)
            if progress > 0 {
                restorePosition(progress, in: item)
            } else {
                isRestoringPlaybackPosition = false
            }
        }
        if playedEpisodeIDs.insert(episode.id).inserted {
            UserDefaults.standard.set(Array(playedEpisodeIDs), forKey: playedEpisodesKey)
        }
        if !isRestoringPlaybackPosition { player.playImmediately(atRate: Float(playbackSpeed)) }
        isPlaying = true
        beginBufferingIfNeeded()
        updateNowPlayingTiming()
        savePlaybackState()
    }

    func togglePlayback() {
        isReturningAfterBreak = false
        setPlaying(!wantsPlayback || playbackHasFailed)
    }

    func playPreview(_ episode: PodcastEpisode, seconds: Double = 30) {
        guard episode.audioURL != nil, seconds.isFinite, seconds > 0 else { return }
        play(episode)
        previewStopPosition = (episodeID: episode.id, position: progress + seconds)
    }

    private func stopPreviewIfNeeded() -> Bool {
        guard let previewStopPosition,
              currentEpisode?.id == previewStopPosition.episodeID,
              progress >= previewStopPosition.position else { return false }
        self.previewStopPosition = nil
        setPlaying(false)
        return true
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        let knownDuration = effectiveDuration
        let safeSeconds = knownDuration > 0 ? min(max(0, seconds), knownDuration) : max(0, seconds)
        if let currentEpisode, safeSeconds < duration - 1,
           completedEpisodeIDs.remove(currentEpisode.id) != nil {
            UserDefaults.standard.set(Array(completedEpisodeIDs), forKey: completedEpisodesKey)
        }
        if let currentEpisode,
           let key = currentEpisode.podcastFeedURL?.absoluteString ?? currentEpisode.podcastTitle,
           let outroSeconds = showSkipSettings[key]?.outroSeconds,
           safeSeconds < duration - Double(outroSeconds) {
            hasSkippedOutroForCurrentEpisode = false
        }
        playbackRequestGeneration &+= 1
        isRestoringPlaybackPosition = false
        player.currentItem?.cancelPendingSeeks()
        player.seek(to: CMTime(seconds: safeSeconds, preferredTimescale: 600))
        progress = safeSeconds
        updateNowPlayingTiming()
        savePlaybackState()
    }

    func skip(by seconds: Double) {
        seek(to: max(0, progress + seconds))
    }

    func setSkipInterval(_ interval: Int) {
        guard Self.skipIntervalOptions.contains(interval) else { return }
        skipInterval = interval
        UserDefaults.standard.set(interval, forKey: skipIntervalKey)
        let preferred = [NSNumber(value: interval)]
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = preferred
        center.skipBackwardCommand.preferredIntervals = preferred
    }

    func introSkipSeconds(for podcast: Podcast) -> Int {
        showSkipSettings[showKey(for: podcast)]?.introSeconds ?? 0
    }

    private func introSkipSeconds(for episode: PodcastEpisode) -> Int {
        guard let key = episode.podcastFeedURL?.absoluteString ?? episode.podcastTitle else { return 0 }
        return showSkipSettings[key]?.introSeconds ?? 0
    }

    func outroSkipSeconds(for podcast: Podcast) -> Int {
        showSkipSettings[showKey(for: podcast)]?.outroSeconds ?? 0
    }

    func setIntroSkipSeconds(_ seconds: Int, for podcast: Podcast) {
        guard Self.showSkipOptions.contains(seconds) else { return }
        let key = showKey(for: podcast)
        var settings = showSkipSettings[key] ?? ShowSkipSettings()
        settings.introSeconds = seconds
        saveSkipSettings(settings, for: key)
    }

    func setOutroSkipSeconds(_ seconds: Int, for podcast: Podcast) {
        guard Self.showSkipOptions.contains(seconds) else { return }
        let key = showKey(for: podcast)
        var settings = showSkipSettings[key] ?? ShowSkipSettings()
        settings.outroSeconds = seconds
        saveSkipSettings(settings, for: key)
    }

    func setPlaybackSpeed(_ speed: Double, forCurrentShow: Bool = true) {
        let value = Self.validSpeed(speed)
        guard value > 0 else { return }
        if forCurrentShow, let currentEpisode, let key = showKey(for: currentEpisode) {
            showSpeeds[key] = value
            UserDefaults.standard.set(showSpeeds, forKey: showSpeedsKey)
            playbackSpeed = value
            if isPlaying { player.rate = Float(value) }
        } else {
            defaultPlaybackSpeed = value
            UserDefaults.standard.set(value, forKey: defaultSpeedKey)
            if currentEpisode.map({ self.speed(for: $0) == value }) ?? true {
                playbackSpeed = value
                if isPlaying { player.rate = Float(value) }
            }
        }
        updateNowPlayingTiming()
    }

    func useDefaultSpeedForCurrentShow() {
        guard let currentEpisode, let key = showKey(for: currentEpisode) else { return }
        showSpeeds.removeValue(forKey: key)
        UserDefaults.standard.set(showSpeeds, forKey: showSpeedsKey)
        playbackSpeed = defaultPlaybackSpeed
        if isPlaying { player.rate = Float(playbackSpeed) }
        updateNowPlayingTiming()
    }

    func setDefaultPlaybackSpeed(_ speed: Double) {
        setPlaybackSpeed(speed, forCurrentShow: false)
    }

    func enqueueNext(_ episode: PodcastEpisode) {
        guard episode.id != currentEpisode?.id, !queue.contains(where: { $0.id == episode.id }) else { return }
        queue.insert(episode, at: 0)
        persistQueue()
    }

    func enqueueLast(_ episode: PodcastEpisode) {
        guard episode.id != currentEpisode?.id, !queue.contains(where: { $0.id == episode.id }) else { return }
        queue.append(episode)
        persistQueue()
    }

    func hasPlayed(_ episode: PodcastEpisode) -> Bool {
        playedEpisodeIDs.contains(episode.id)
    }

    func recordAppOpened() {
        let now = Date().timeIntervalSince1970
        let previous = UserDefaults.standard.double(forKey: lastAppOpenedAtKey)
        if previous > 0, now - previous >= 3 * 24 * 60 * 60 {
            isReturningAfterBreak = true
        }
        UserDefaults.standard.set(now, forKey: lastAppOpenedAtKey)
    }

    var hasResumableEpisode: Bool {
        guard let currentEpisode,
              playedEpisodeIDs.contains(currentEpisode.id),
              !completedEpisodeIDs.contains(currentEpisode.id) else { return false }
        let knownDuration = effectiveDuration
        return knownDuration <= 0 || progress < knownDuration - 1
    }

    var shouldShowResumePlayer: Bool {
        hasResumableEpisode && currentEpisode?.id != dismissedResumeEpisodeID
    }

    func dismissResumePlayer() {
        guard let currentEpisode else { return }
        setPlaying(false)
        dismissedResumeEpisodeID = currentEpisode.id
        UserDefaults.standard.set(currentEpisode.id, forKey: dismissedResumeEpisodeKey)
    }

    private func clearDismissedResumeEpisode() {
        guard dismissedResumeEpisodeID != nil else { return }
        dismissedResumeEpisodeID = nil
        UserDefaults.standard.removeObject(forKey: dismissedResumeEpisodeKey)
    }

    func markPlayed(_ episode: PodcastEpisode, played: Bool) {
        if played { playedEpisodeIDs.insert(episode.id) }
        else { playedEpisodeIDs.remove(episode.id) }
        UserDefaults.standard.set(Array(playedEpisodeIDs), forKey: playedEpisodesKey)
    }

    func clearRecentEpisodes() {
        recentEpisodes = []
        UserDefaults.standard.removeObject(forKey: recentEpisodesKey)
    }

    private func recordRecentlyPlayed(_ episode: PodcastEpisode) {
        let recent = PodcastEpisode(
            id: episode.id,
            title: episode.title,
            summary: String(episode.summary.prefix(1_500)),
            publishedAt: episode.publishedAt,
            audioURL: episode.audioURL,
            artworkURL: episode.artworkURL,
            podcastTitle: episode.podcastTitle,
            podcastFeedURL: episode.podcastFeedURL,
            durationSeconds: episode.durationSeconds,
            transcripts: [],
            chaptersURL: nil,
            inlineChapters: [],
            people: [],
            isTrailer: episode.isTrailer
        )
        recentEpisodes.removeAll { $0.id == recent.id }
        recentEpisodes.insert(recent, at: 0)
        if recentEpisodes.count > 20 { recentEpisodes.removeLast(recentEpisodes.count - 20) }
        if let data = try? JSONEncoder().encode(recentEpisodes) {
            UserDefaults.standard.set(data, forKey: recentEpisodesKey)
        }
    }

    func removeFromQueue(_ episode: PodcastEpisode) {
        queue.removeAll { $0.id == episode.id }
        persistQueue()
    }

    func clearQueue() {
        queue.removeAll()
        persistQueue()
    }

    func startSleepTimer(minutes: Int) {
        guard minutes > 0 else { return }
        sleepTimerTask?.cancel()
        cancelChapterSleepTimer()
        stopAfterCurrentEpisode = false
        sleepTimerActive = true
        sleepTimerTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            } catch {
                return
            }
            guard let self else { return }
            self.sleepTimerActive = false
            self.setPlaying(false)
        }
    }

    func cancelSleepTimer() {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerActive = false
        stopAfterCurrentEpisode = false
        cancelChapterSleepTimer()
    }

    func stopAfterEpisode() {
        cancelSleepTimer()
        stopAfterCurrentEpisode = true
    }

    var canSleepAtChapterEnd: Bool { nextChapterEnd != nil }

    func registerChapters(_ chapters: [PodcastChapter], for episode: PodcastEpisode) {
        guard currentEpisode?.id == episode.id else { return }
        currentChapters = chapters.sorted { $0.startTime < $1.startTime }
    }

    func startSleepTimerAtChapterEnd() {
        guard let currentEpisode, let endTime = nextChapterEnd else { return }
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        stopAfterCurrentEpisode = false
        sleepTimerActive = true
        chapterSleepTimerActive = true
        chapterSleepTarget = (episodeID: currentEpisode.id, time: endTime)
    }

    func playQueued(_ episode: PodcastEpisode) {
        removeFromQueue(episode)
        play(episode)
    }

    private func playNextOrPause() {
        guard player.currentItem != nil else { return }
        if let currentEpisode, completedEpisodeIDs.insert(currentEpisode.id).inserted {
            UserDefaults.standard.set(Array(completedEpisodeIDs), forKey: completedEpisodesKey)
        }
        if stopAfterCurrentEpisode {
            stopAfterCurrentEpisode = false
            setPlaying(false)
            return
        }
        if !queue.isEmpty {
            let next = queue.removeFirst()
            persistQueue()
            play(next)
        } else {
            if effectiveDuration > 0 { progress = effectiveDuration }
            setPlaying(false)
        }
    }

    private func persistQueue() {
        if let data = try? JSONEncoder().encode(queue) {
            UserDefaults.standard.set(data, forKey: queueStateKey)
        }
    }

    private func speed(for episode: PodcastEpisode) -> Double {
        guard let key = showKey(for: episode) else { return defaultPlaybackSpeed }
        return showSpeeds[key] ?? defaultPlaybackSpeed
    }

    private func showKey(for episode: PodcastEpisode) -> String? {
        episode.podcastFeedURL?.absoluteString ?? episode.podcastTitle
    }

    private func showKey(for podcast: Podcast) -> String {
        podcast.feedURL?.absoluteString ?? podcast.title
    }

    private func saveSkipSettings(_ settings: ShowSkipSettings, for key: String) {
        if settings.introSeconds == 0 && settings.outroSeconds == 0 {
            showSkipSettings.removeValue(forKey: key)
        } else {
            showSkipSettings[key] = settings
        }
        if let data = try? JSONEncoder().encode(showSkipSettings) {
            UserDefaults.standard.set(data, forKey: showSkipSettingsKey)
        }
    }

    private var nextChapterEnd: Double? {
        guard let currentEpisode else { return nil }
        let chapters = currentChapters.isEmpty
            ? (currentEpisode.inlineChapters.isEmpty
                ? PodcastTimestampParser.chapters(in: currentEpisode.summary)
                : currentEpisode.inlineChapters)
            : currentChapters
        return chapters
            .map(\.startTime)
            .filter { $0.isFinite && $0 > progress + 0.25 }
            .min()
    }

    private func stopAtChapterEndIfNeeded() -> Bool {
        guard let target = chapterSleepTarget else { return false }
        guard currentEpisode?.id == target.episodeID else {
            cancelChapterSleepTimer()
            return false
        }
        guard progress >= target.time else { return false }
        cancelChapterSleepTimer()
        sleepTimerActive = false
        setPlaying(false)
        return true
    }

    private func cancelChapterSleepTimer() {
        if chapterSleepTimerActive { sleepTimerActive = false }
        chapterSleepTarget = nil
        chapterSleepTimerActive = false
    }

    private func skipConfiguredOutroIfNeeded() {
        guard isPlaying,
              !hasSkippedOutroForCurrentEpisode,
              let currentEpisode,
              let key = currentEpisode.podcastFeedURL?.absoluteString ?? currentEpisode.podcastTitle,
              let outroSeconds = showSkipSettings[key]?.outroSeconds,
              outroSeconds > 0,
              duration > Double(outroSeconds + 30),
              progress >= duration - Double(outroSeconds) else { return }
        hasSkippedOutroForCurrentEpisode = true
        progress = duration
        playNextOrPause()
    }

    private static func validSpeed(_ speed: Double) -> Double {
        guard speed.isFinite, speed > 0 else { return 1 }
        return min(max(speed, 0.5), 3)
    }

    static let skipIntervalOptions = [10, 15, 30, 45, 60]
    static let showSkipOptions = [0, 5, 10, 15, 20, 30, 45, 60]

    func stop() {
        setPlaying(false)
    }

    func resetAllData() {
        wantsPlayback = false
        isPlaying = false
        shouldResumeAfterInterruption = false
        playbackRequestGeneration &+= 1
        player.currentItem?.cancelPendingSeeks()
        player.pause()
        player.replaceCurrentItem(with: nil)
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        cancelChapterSleepTimer()
        resetPlaybackLoadState()

        currentEpisode = nil
        currentArtwork = nil
        currentChapters = []
        progress = 0
        duration = 0
        queue = []
        playbackSpeed = 1
        skipInterval = 15
        sleepTimerActive = false
        chapterSleepTimerActive = false
        stopAfterCurrentEpisode = false
        playedEpisodeIDs = []
        completedEpisodeIDs = []
        recentEpisodes = []
        isReturningAfterBreak = false
        playbackHasFailed = false
        isConnectionInterrupted = false
        connectionNoticeVersion = 0
        dismissedResumeEpisodeID = nil
        showSkipSettings = [:]
        showSpeeds = [:]
        defaultPlaybackSpeed = 1
        episodeProgress = [:]
        previewStopPosition = nil
        hasSkippedOutroForCurrentEpisode = false
        lastPersistedPosition = -5
        isRestoringPlaybackPosition = false

        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func savePlaybackState() {
        guard let currentEpisode, progress.isFinite, effectiveDuration.isFinite else { return }
        let savedDuration = max(0, effectiveDuration)
        episodeProgress[currentEpisode.id] = EpisodeProgress(
            position: max(0, progress),
            duration: savedDuration,
            updatedAt: Date()
        )
        if episodeProgress.count > 100 {
            let staleIDs = episodeProgress.sorted { $0.value.updatedAt < $1.value.updatedAt }
                .prefix(episodeProgress.count - 100)
                .map(\.key)
            staleIDs.forEach { episodeProgress.removeValue(forKey: $0) }
        }
        if let data = try? JSONEncoder().encode(episodeProgress) {
            UserDefaults.standard.set(data, forKey: episodeProgressKey)
        }
        let state = PlaybackState(episode: currentEpisode, progress: progress, duration: savedDuration)
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: playbackStateKey)
            lastPersistedPosition = progress
        }
    }

    @discardableResult
    private func activateAudioSession() -> Bool {
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                mode: .spokenAudio,
                policy: .longFormAudio,
                // Playback already enables AirPlay and Bluetooth A2DP. Explicit allowAirPlay
                // is only valid for playAndRecord and can make setCategory fail.
                options: []
            )
            try AVAudioSession.sharedInstance().setActive(true)
            return true
        } catch {
            NSLog("CASTR audio session setup failed: %@", error.localizedDescription)
            return false
        }
    }

    private func observePlaybackItem(_ item: AVPlayerItem) {
        itemStatusObservation?.invalidate()
        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            let status = item.status
            Task { @MainActor [weak self] in
                guard let self, item === self.player.currentItem, status == .failed else { return }
                self.playbackHasFailed = true
                if !self.isBuffering {
                    self.isPlaying = true
                    self.beginBufferingIfNeeded()
                }
                self.isPlaying = false
            }
        }
    }

    private func handlePlayerTimeControlChange() {
        switch player.timeControlStatus {
        case .waitingToPlayAtSpecifiedRate:
            beginBufferingIfNeeded()
        case .playing:
            guard currentEpisode != nil, wantsPlayback else {
                player.pause()
                return
            }
            isPlaying = true
            playbackHasFailed = false
            resetPlaybackLoadState()
        case .paused:
            if !wantsPlayback {
                isPlaying = false
                resetPlaybackLoadState()
            }
        @unknown default:
            break
        }
    }

    private func beginBufferingIfNeeded() {
        guard currentEpisode != nil, wantsPlayback, !isBuffering else { return }
        isBuffering = true
        shouldShowConnectingOrb = false
        longBufferingTask?.cancel()
        longBufferingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled, self.isBuffering else { return }
                self.shouldShowConnectingOrb = true

                try await Task.sleep(for: .seconds(7))
                guard !Task.isCancelled, self.isBuffering else { return }
                self.notifyConnectionInterruptedAndRetry()

                try await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled, self.isBuffering else { return }
                self.notifyConnectionInterruptedAndRetry()

                while self.isBuffering && !Task.isCancelled {
                    try await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled, self.isBuffering else { return }
                    self.notifyConnectionInterruptedAndRetry()
                }
            } catch {
                return
            }
        }
    }

    private func notifyConnectionInterruptedAndRetry() {
        isConnectionInterrupted = true
        connectionNoticeVersion &+= 1
        retryStalledPlayback()
    }

    private func resetPlaybackLoadState() {
        longBufferingTask?.cancel()
        longBufferingTask = nil
        isBuffering = false
        shouldShowConnectingOrb = false
        isConnectionInterrupted = false
    }

    private func retryStalledPlayback() {
        guard wantsPlayback, let episode = currentEpisode else { return }
        guard playbackHasFailed, let audioURL = episode.audioURL else {
            player.playImmediately(atRate: Float(playbackSpeed))
            isPlaying = true
            return
        }

        guard activateAudioSession() else { return }
        let resumePosition = max(0, progress)
        let asset = AVURLAsset(url: audioURL, options: [
            "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "CASTR/1.0", "Accept-Language": "en"]
        ])
        let item = AVPlayerItem(asset: asset)
        playbackRequestGeneration &+= 1
        isRestoringPlaybackPosition = true
        player.replaceCurrentItem(with: item)
        observePlaybackItem(item)
        restorePosition(resumePosition, in: item)
    }

    private func restorePosition(_ position: Double, in item: AVPlayerItem) {
        isRestoringPlaybackPosition = true
        let generation = playbackRequestGeneration
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600)) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self, generation == self.playbackRequestGeneration,
                      self.player.currentItem === item else { return }
                self.isRestoringPlaybackPosition = false
                guard finished else { return }
                self.progress = position
                if self.wantsPlayback {
                    self.isPlaying = true
                    self.player.playImmediately(atRate: Float(self.playbackSpeed))
                }
                self.updateNowPlayingTiming()
                self.savePlaybackState()
            }
        }
    }

    private func retryCurrentEpisode() {
        guard let currentEpisode, activateAudioSession() else { return }
        wantsPlayback = true
        clearDismissedResumeEpisode()
        if player.currentItem == nil {
            play(currentEpisode)
            return
        }
        isPlaying = true
        retryStalledPlayback()
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.skipForwardCommand.isEnabled = true
        center.skipBackwardCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true
        let storedSkipInterval = UserDefaults.standard.integer(forKey: skipIntervalKey)
        let interval = Self.skipIntervalOptions.contains(storedSkipInterval) ? storedSkipInterval : 15
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: interval)]
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: interval)]

        remoteCommandTargets = [
            (center.playCommand, center.playCommand.addTarget { [weak self] _ in
                guard self != nil else { return .commandFailed }
                Task { @MainActor [weak self] in self?.setPlaying(true) }
                return .success
            }),
            (center.pauseCommand, center.pauseCommand.addTarget { [weak self] _ in
                guard self != nil else { return .commandFailed }
                Task { @MainActor [weak self] in self?.setPlaying(false) }
                return .success
            }),
            (center.togglePlayPauseCommand, center.togglePlayPauseCommand.addTarget { [weak self] _ in
                guard self != nil else { return .commandFailed }
                Task { @MainActor [weak self] in self?.togglePlayback() }
                return .success
            }),
            (center.skipForwardCommand, center.skipForwardCommand.addTarget { [weak self] _ in
                guard self != nil else { return .commandFailed }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.skip(by: Double(self.skipInterval))
                }
                return .success
            }),
            (center.skipBackwardCommand, center.skipBackwardCommand.addTarget { [weak self] _ in
                guard self != nil else { return .commandFailed }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.skip(by: -Double(self.skipInterval))
                }
                return .success
            }),
            (center.changePlaybackPositionCommand, center.changePlaybackPositionCommand.addTarget { [weak self] event in
                guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
                guard self != nil else { return .commandFailed }
                let position = event.positionTime
                Task { @MainActor [weak self] in self?.seek(to: position) }
                return .success
            })
        ]
    }

    private func setPlaying(_ playing: Bool) {
        guard currentEpisode != nil else { return }
        shouldResumeAfterInterruption = false
        if !playing {
            wantsPlayback = false
            playbackRequestGeneration &+= 1
            player.currentItem?.cancelPendingSeeks()
            isRestoringPlaybackPosition = false
            captureCurrentPosition()
            player.pause()
            isPlaying = false
            resetPlaybackLoadState()
            updateNowPlayingTiming()
            savePlaybackState()
            return
        }
        if playbackHasFailed {
            retryCurrentEpisode()
            return
        }
        if let currentEpisode, player.currentItem == nil {
            play(currentEpisode)
            return
        }
        guard activateAudioSession() else { return }
        wantsPlayback = true
        clearDismissedResumeEpisode()
        player.playImmediately(atRate: Float(playbackSpeed))
        isPlaying = true
        beginBufferingIfNeeded()
        updateNowPlayingTiming()
        savePlaybackState()
    }

    private func captureCurrentPosition() {
        guard !isRestoringPlaybackPosition, player.currentItem != nil else { return }
        let currentTime = player.currentTime().seconds
        if currentTime.isFinite { progress = max(0, currentTime) }
    }

    private func observeAudioSession() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            guard let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor [weak self] in
                self?.handleAudioInterruption(type: type, options: options)
            }
        }
        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            Task { @MainActor [weak self] in self?.setPlaying(false) }
        }
    }

    private func handleAudioInterruption(type: UInt, options: UInt) {
        switch AVAudioSession.InterruptionType(rawValue: type) {
        case .began:
            let resumeWhenAllowed = wantsPlayback
            setPlaying(false)
            shouldResumeAfterInterruption = resumeWhenAllowed
        case .ended:
            let resumeWhenAllowed = shouldResumeAfterInterruption
            shouldResumeAfterInterruption = false
            if resumeWhenAllowed, AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                setPlaying(true)
            }
        default:
            break
        }
    }

    private func publishNowPlaying(_ episode: PodcastEpisode, artwork: UIImage?) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: episode.title,
            MPMediaItemPropertyArtist: episode.podcastTitle ?? "CASTR",
            MPMediaItemPropertyAlbumTitle: episode.podcastTitle ?? "CASTR",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackSpeed : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
        if effectiveDuration > 0 { info[MPMediaItemPropertyPlaybackDuration] = effectiveDuration }
        if let artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func updateNowPlayingTiming() {
        guard let currentEpisode else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = progress
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? playbackSpeed : 0.0
        if effectiveDuration > 0 { info[MPMediaItemPropertyPlaybackDuration] = effectiveDuration }
        info[MPMediaItemPropertyTitle] = currentEpisode.title
        info[MPMediaItemPropertyArtist] = currentEpisode.podcastTitle ?? "CASTR"
        info[MPMediaItemPropertyAlbumTitle] = currentEpisode.podcastTitle ?? "CASTR"
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadArtwork(for episode: PodcastEpisode) {
        artworkTask?.cancel()
        guard let url = episode.artworkURL else { return }
        artworkTask = Task { [weak self] in
            guard let data = try? await PrivacyNetwork.artworkData(from: url),
                  let image = UIImage(data: data), !Task.isCancelled else { return }
            guard let self, self.currentEpisode?.id == episode.id else { return }
            self.currentArtwork = image
            self.publishNowPlaying(episode, artwork: image)
        }
    }
}

private struct PlaybackState: Codable {
    let episode: PodcastEpisode
    let progress: Double
    let duration: Double
}

private struct EpisodeProgress: Codable {
    let position: Double
    let duration: Double
    let updatedAt: Date
}

private struct ShowSkipSettings: Codable {
    var introSeconds = 0
    var outroSeconds = 0
}
