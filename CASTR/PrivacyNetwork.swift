import Foundation

enum PrivacyNetwork {
    private static let artworkCache = ArtworkDataCache()

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.httpAdditionalHeaders = [
            "User-Agent": "CASTR/1.0",
            "Accept-Language": "en"
        ]
        return URLSession(configuration: configuration)
    }()

    static func clearArtworkCache() async { await artworkCache.clear() }

    static func artworkData(from url: URL) async throws -> Data {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else {
            throw URLError(.unsupportedURL)
        }
        return try await artworkCache.data(for: url)
    }
}

private actor ArtworkDataCache {
    private var cachedData: [URL: Data] = [:]
    private var recentlyUsed: [URL] = []
    private var inFlight: [URL: Task<Data, Error>] = [:]
    private var cachedByteCount = 0
    private var generation = 0

    func clear() {
        generation += 1
        inFlight.values.forEach { $0.cancel() }
        inFlight.removeAll()
        cachedData.removeAll()
        recentlyUsed.removeAll()
        cachedByteCount = 0
    }

    private let maximumArtworkSize = 12 * 1_024 * 1_024
    private let maximumCacheSize = 32 * 1_024 * 1_024

    func data(for url: URL) async throws -> Data {
        if let data = cachedData[url] {
            markRecentlyUsed(url)
            return data
        }
        if let task = inFlight[url] { return try await task.value }

        let task = Task<Data, Error> {
            let (temporaryURL, response) = try await PrivacyNetwork.session.download(from: url)
            defer { try? FileManager.default.removeItem(at: temporaryURL) }
            let attributes = try? FileManager.default.attributesOfItem(atPath: temporaryURL.path)
            guard let response = response as? HTTPURLResponse,
                  (200..<300).contains(response.statusCode),
                  let fileSize = attributes?[.size] as? NSNumber,
                  fileSize.intValue <= self.maximumArtworkSize else {
                throw URLError(.badServerResponse)
            }
            return try Data(contentsOf: temporaryURL, options: [.mappedIfSafe])
        }

        let requestGeneration = generation
        inFlight[url] = task
        do {
            let data = try await task.value
            guard requestGeneration == generation else { throw CancellationError() }
            inFlight[url] = nil
            insert(data, for: url)
            return data
        } catch {
            if requestGeneration == generation { inFlight[url] = nil }
            throw error
        }
    }

    private func insert(_ data: Data, for url: URL) {
        guard data.count <= maximumArtworkSize else { return }
        if let previous = cachedData.removeValue(forKey: url) {
            cachedByteCount -= previous.count
            recentlyUsed.removeAll { $0 == url }
        }
        cachedData[url] = data
        cachedByteCount += data.count
        recentlyUsed.append(url)

        while cachedByteCount > maximumCacheSize, let oldest = recentlyUsed.first {
            recentlyUsed.removeFirst()
            if let removed = cachedData.removeValue(forKey: oldest) {
                cachedByteCount -= removed.count
            }
        }
    }

    private func markRecentlyUsed(_ url: URL) {
        recentlyUsed.removeAll { $0 == url }
        recentlyUsed.append(url)
    }
}
