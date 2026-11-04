import Combine
import CryptoKit
import Foundation

@MainActor
final class PodcastDownloads: ObservableObject {
    @Published private(set) var episodes: [SavedEpisode] = []
    @Published private(set) var downloadingIDs: Set<String> = []
    @Published private(set) var failedDownloadIDs: Set<String> = []
    @Published private(set) var checkingAvailabilityIDs: Set<String> = []
    @Published private(set) var availabilityCheckErrorIDs: Set<String> = []

    private let storageKey = "castr.offline-episodes"
    private var resetGeneration = UUID()
    private var downloadTasks: [String: Task<(URL, URLResponse), Error>] = [:]
    private var availabilityTasks: [String: Task<[PodcastEpisode], Error>] = [:]
    private let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent("OfflineEpisodes", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    init() {
        let stored = (try? JSONDecoder().decode([SavedEpisode].self, from: UserDefaults.standard.data(forKey: storageKey) ?? Data())) ?? []
        episodes = stored.compactMap { saved in
            guard FileManager.default.fileExists(atPath: fileURL(for: saved.id).path) else { return nil }
            var retained = saved
            retained.expiresAt = .distantFuture
            return retained
        }
        persist()
    }

    func contains(_ episode: PodcastEpisode) -> Bool { episodes.contains { $0.id == episode.id } }
    func isDownloading(_ episode: PodcastEpisode) -> Bool { downloadingIDs.contains(episode.id) }
    func hasDownloadFailed(_ episode: PodcastEpisode) -> Bool { failedDownloadIDs.contains(episode.id) }
    func clearDownloadFailure(_ episode: PodcastEpisode) { failedDownloadIDs.remove(episode.id) }
    var totalBytes: Int64 { episodes.reduce(0) { $0 + $1.bytes } }
    var totalSize: String { ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file) }

    func save(_ episode: PodcastEpisode) async {
        guard let source = episode.audioURL, !contains(episode), !isDownloading(episode) else { return }
        failedDownloadIDs.remove(episode.id)
        downloadingIDs.insert(episode.id)
        let generation = resetGeneration
        defer {
            if generation == resetGeneration {
                downloadingIDs.remove(episode.id)
                downloadTasks[episode.id] = nil
            }
        }
        do {
            var request = URLRequest(url: source)
            request.setValue("CASTR/1.0", forHTTPHeaderField: "User-Agent")
            let downloadTask = Task { try await PrivacyNetwork.session.download(for: request) }
            downloadTasks[episode.id] = downloadTask
            let (temporaryURL, response) = try await withTaskCancellationHandler {
                try await downloadTask.value
            } onCancel: {
                downloadTask.cancel()
            }
            defer { try? FileManager.default.removeItem(at: temporaryURL) }
            guard generation == resetGeneration, !Task.isCancelled else { return }
            guard let response = response as? HTTPURLResponse,
                  (200..<300).contains(response.statusCode) else {
                throw URLError(.badServerResponse)
            }
            var destination = fileURL(for: episode.id)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
            var fileValues = URLResourceValues()
            fileValues.isExcludedFromBackup = true
            try? destination.setResourceValues(fileValues)
            let bytes = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            episodes.insert(SavedEpisode(id: episode.id, title: episode.title, summary: episode.summary, publishedAt: episode.publishedAt, audioURL: destination, artworkURL: episode.artworkURL, podcastTitle: episode.podcastTitle, podcastFeedURL: episode.podcastFeedURL, durationSeconds: episode.durationSeconds, bytes: bytes, expiresAt: .distantFuture), at: 0)
            persist()
        } catch {
            guard generation == resetGeneration, !Task.isCancelled,
                  !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
            failedDownloadIDs.insert(episode.id)
        }
    }

    func reconcileAvailability(for feedURL: URL, with onlineEpisodes: [PodcastEpisode]) {
        guard onlineEpisodes.contains(where: { !$0.isTrailer }) else { return }
        var changed = false
        for index in episodes.indices where episodes[index].podcastFeedURL == feedURL {
            let saved = episodes[index]
            let isStillListed = onlineEpisodes.contains { onlineEpisode in
                if onlineEpisode.id == saved.id { return true }
                guard onlineEpisode.title.compare(saved.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame else { return false }
                guard let savedDate = saved.publishedAt, let onlineDate = onlineEpisode.publishedAt else { return false }
                return abs(savedDate.timeIntervalSince(onlineDate)) < 86_400
            }
            let isUnavailable = !isStillListed
            guard saved.isUnavailableFromOfficialFeed != isUnavailable else { continue }
            episodes[index].isUnavailableFromOfficialFeed = isUnavailable
            changed = true
        }
        availabilityCheckErrorIDs.subtract(episodes.filter { $0.podcastFeedURL == feedURL }.map(\.id))
        if changed { persist() }
    }

    func checkAvailability(_ saved: SavedEpisode) async {
        guard let feedURL = saved.podcastFeedURL,
              !checkingAvailabilityIDs.contains(saved.id) else { return }
        checkingAvailabilityIDs.insert(saved.id)
        availabilityCheckErrorIDs.remove(saved.id)
        let generation = resetGeneration
        defer {
            if generation == resetGeneration {
                checkingAvailabilityIDs.remove(saved.id)
                availabilityTasks[saved.id] = nil
            }
        }

        let podcast = Podcast(
            id: 0,
            title: saved.podcastTitle ?? feedURL.host ?? "Podcast",
            author: "",
            artworkURL: saved.artworkURL,
            feedURL: feedURL,
            episodeCount: 0,
            catalogSource: .customRSS
        )
        do {
            let availabilityTask = Task { try await PodcastCatalog().episodes(for: podcast) }
            availabilityTasks[saved.id] = availabilityTask
            let onlineEpisodes = try await withTaskCancellationHandler {
                try await availabilityTask.value
            } onCancel: {
                availabilityTask.cancel()
            }
            guard generation == resetGeneration, !Task.isCancelled,
                  episodes.contains(where: { $0.id == saved.id }) else { return }
            guard onlineEpisodes.contains(where: { !$0.isTrailer }) else {
                availabilityCheckErrorIDs.insert(saved.id)
                return
            }
            reconcileAvailability(for: feedURL, with: onlineEpisodes)
        } catch {
            guard generation == resetGeneration, !Task.isCancelled,
                  episodes.contains(where: { $0.id == saved.id }),
                  !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
            availabilityCheckErrorIDs.insert(saved.id)
        }
    }

    func remove(_ episode: SavedEpisode) {
        availabilityTasks.removeValue(forKey: episode.id)?.cancel()
        checkingAvailabilityIDs.remove(episode.id)
        availabilityCheckErrorIDs.remove(episode.id)
        try? FileManager.default.removeItem(at: fileURL(for: episode.id))
        episodes.removeAll { $0.id == episode.id }
        persist()
    }

    func removeAll() {
        // Invalidate suspended callbacks before cancelling: none may restore
        // a deleted episode or persist old state after the full app reset.
        resetGeneration = UUID()
        downloadTasks.values.forEach { $0.cancel() }
        availabilityTasks.values.forEach { $0.cancel() }
        downloadTasks.removeAll()
        availabilityTasks.removeAll()
        downloadingIDs.removeAll()
        failedDownloadIDs.removeAll()
        checkingAvailabilityIDs.removeAll()
        availabilityCheckErrorIDs.removeAll()
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        episodes = []
        persist()
    }

    func playable(_ episode: SavedEpisode) -> PodcastEpisode {
        PodcastEpisode(id: episode.id, title: episode.title, summary: episode.summary, publishedAt: episode.publishedAt, audioURL: fileURL(for: episode.id), artworkURL: episode.artworkURL, podcastTitle: episode.podcastTitle, podcastFeedURL: episode.podcastFeedURL, durationSeconds: episode.durationSeconds)
    }

    private func fileURL(for id: String) -> URL {
        let safeName = SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(safeName).appendingPathExtension("audio")
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(episodes) { UserDefaults.standard.set(data, forKey: storageKey) }
    }
}

struct SavedEpisode: Codable, Identifiable {
    let id: String
    let title: String
    let summary: String
    let publishedAt: Date?
    let audioURL: URL
    let artworkURL: URL?
    let podcastTitle: String?
    let podcastFeedURL: URL?
    var durationSeconds: Double? = nil
    let bytes: Int64
    var expiresAt: Date
    var isUnavailableFromOfficialFeed = false

    private enum CodingKeys: String, CodingKey {
        case id, title, summary, publishedAt, audioURL, artworkURL, podcastTitle, podcastFeedURL, durationSeconds, bytes, expiresAt
        case isUnavailableFromOfficialFeed
    }

    init(id: String, title: String, summary: String, publishedAt: Date?, audioURL: URL, artworkURL: URL?, podcastTitle: String?, podcastFeedURL: URL?, durationSeconds: Double? = nil, bytes: Int64, expiresAt: Date, isUnavailableFromOfficialFeed: Bool = false) {
        self.id = id
        self.title = title
        self.summary = summary
        self.publishedAt = publishedAt
        self.audioURL = audioURL
        self.artworkURL = artworkURL
        self.podcastTitle = podcastTitle
        self.podcastFeedURL = podcastFeedURL
        self.durationSeconds = durationSeconds.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        self.bytes = bytes
        self.expiresAt = expiresAt
        self.isUnavailableFromOfficialFeed = isUnavailableFromOfficialFeed
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        summary = try values.decode(String.self, forKey: .summary)
        publishedAt = try values.decodeIfPresent(Date.self, forKey: .publishedAt)
        audioURL = try values.decode(URL.self, forKey: .audioURL)
        artworkURL = try values.decodeIfPresent(URL.self, forKey: .artworkURL)
        podcastTitle = try values.decodeIfPresent(String.self, forKey: .podcastTitle)
        podcastFeedURL = try values.decodeIfPresent(URL.self, forKey: .podcastFeedURL)
        durationSeconds = try values.decodeIfPresent(Double.self, forKey: .durationSeconds)
            .flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        bytes = try values.decode(Int64.self, forKey: .bytes)
        expiresAt = try values.decode(Date.self, forKey: .expiresAt)
        isUnavailableFromOfficialFeed = try values.decodeIfPresent(Bool.self, forKey: .isUnavailableFromOfficialFeed) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(title, forKey: .title)
        try values.encode(summary, forKey: .summary)
        try values.encodeIfPresent(publishedAt, forKey: .publishedAt)
        try values.encode(audioURL, forKey: .audioURL)
        try values.encodeIfPresent(artworkURL, forKey: .artworkURL)
        try values.encodeIfPresent(podcastTitle, forKey: .podcastTitle)
        try values.encodeIfPresent(podcastFeedURL, forKey: .podcastFeedURL)
        try values.encodeIfPresent(durationSeconds, forKey: .durationSeconds)
        try values.encode(bytes, forKey: .bytes)
        try values.encode(expiresAt, forKey: .expiresAt)
        try values.encode(isUnavailableFromOfficialFeed, forKey: .isUnavailableFromOfficialFeed)
    }
}
