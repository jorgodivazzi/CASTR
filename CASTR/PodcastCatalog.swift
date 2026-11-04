import Foundation
import CryptoKit
import Security

enum LegacyCredentialPurge {
    private static let completionKey = "castr.privacy.legacyCredentialsPurged.v1"
    private static let services = ["CASTR.podcast-index", "CASTR.crypto-price-api"]

    static func runOnce() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: completionKey) else { return }

        guard clearAll() else { return }
        defaults.set(true, forKey: completionKey)
    }

    @discardableResult
    static func clearAll() -> Bool {
        // Attempt every service even if deleting one of them fails.
        let statuses = services.map { service in
            let status = SecItemDelete([
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service
            ] as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "castr.priceTicker.customAPI.header")
        defaults.removeObject(forKey: "castr.priceTicker.customAPI.keyVersion")
        return statuses.allSatisfy { $0 }
    }
}

enum PodcastCatalogError: LocalizedError {
    case invalidURL
    case badResponse
    case feedUnavailable
    case missingFeed
    case personSearchUnavailable
    case unauthorized

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Die Suche konnte nicht vorbereitet werden."
        case .badResponse: "Der Podcast-Katalog ist gerade nicht erreichbar."
        case .feedUnavailable: "Der Podcast-Feed konnte nicht geladen werden. Prüfe die Verbindung und versuche es erneut."
        case .missingFeed: "Für diesen Podcast ist kein RSS-Feed verfügbar."
        case .personSearchUnavailable: "Die Personensuche ist derzeit nicht verfügbar."
        case .unauthorized: "Podcast Index hat die App-Verbindung abgelehnt. Die Suche ist zurzeit nicht verfügbar."
        }
    }
}

struct PodcastCatalog {
    let featuredPodcasts = [
        Podcast(
            id: -1,
            title: "Nodesignal – Deine Bitcoin-Frequenz",
            author: "Die Nodesignal Crew",
            artworkURL: URL(string: "https://assets.podhome.fm/24263e26-0aa8-432a-467a-08dc1370a35c/638479937760580471Logo_Nodesignal_Podcast.jpg"),
            feedURL: URL(string: "https://serve.podhome.fm/rss/e8df0b13-47de-544a-99b7-ec7cbd960a16"),
            episodeCount: 0,
            catalogSource: .featured,
            language: "de"
        ),
        Podcast(
            id: -2,
            title: "Einundzwanzig, der Bitcoin Podcast",
            author: "Einundzwanzig",
            artworkURL: URL(string: "https://d3t3ozftmdmh3i.cloudfront.net/production/podcast_uploaded_nologo/2173598/2173598-1602858626067-eff3149ca679a.jpg"),
            feedURL: URL(string: "https://einundzwanzig.space/feed.xml"),
            episodeCount: 0,
            catalogSource: .featured,
            language: "de"
        ),
        Podcast(
            id: -3,
            title: "Blocktrainer Bitcoin Podcast · Re:set",
            author: "Blocktrainer",
            artworkURL: URL(string: "https://assets.podhome.fm/420475bd-b7c1-4acd-b845-08dc305f25bd/639285414062596943638958837903166747podcast_thumbnail_news.jpg"),
            feedURL: URL(string: "https://serve.podhome.fm/rss/420475bd-b7c1-4acd-b845-08dc305f25bd"),
            episodeCount: 0,
            catalogSource: .featured,
            language: "de"
        )
    ]

    private struct AppleSearchResponse: Decodable {
        let results: [Podcast]
    }

    private struct PodcastIndexSearchResponse: Decodable {
        let feeds: [Feed]

        struct Feed: Decodable {
            let id: Int
            let title: String
            let author: String?
            let ownerName: String?
            let artwork: String?
            let image: String?
            let url: String
            let episodeCount: Int?
            let language: String?

            var podcast: Podcast? {
                guard let feedURL = URL(string: url), ["http", "https"].contains(feedURL.scheme?.lowercased() ?? "") else { return nil }
                return Podcast(
                    id: id,
                    title: title,
                    author: author ?? ownerName ?? "Unbekannter Podcast",
                    artworkURL: URL(string: artwork ?? image ?? ""),
                    feedURL: feedURL,
                    episodeCount: episodeCount ?? 0,
                    catalogSource: .podcastIndex,
                    language: language
                )
            }
        }
    }

    private struct PodcastIndexTrendingResponse: Decodable {
        let feeds: [Feed]

        struct Feed: Decodable {
            let id: Int
            let title: String?
            let author: String?
            let ownerName: String?
            let artwork: String?
            let image: String?
            let url: String?
            let episodeCount: Int?
            let language: String?

            var podcast: Podcast? {
                guard let title, !title.isEmpty,
                      let url, let feedURL = URL(string: url),
                      ["http", "https"].contains(feedURL.scheme?.lowercased() ?? ""),
                      feedURL.host != nil else { return nil }
                return Podcast(
                    id: id,
                    title: title,
                    author: author ?? ownerName ?? "Unbekannter Podcast",
                    artworkURL: URL(string: artwork ?? image ?? ""),
                    feedURL: feedURL,
                    episodeCount: episodeCount ?? 0,
                    catalogSource: .podcastIndex,
                    language: language
                )
            }
        }
    }

    private struct PodcastIndexPersonSearchResponse: Decodable {
        let items: [Item]

        struct Item: Decodable {
            let id: Int?
            let title: String?
            let description: String?
            let datePublished: Int?
            let enclosureUrl: String?
            let image: String?
            let feedImage: String?
            let feedId: Int?
            let feedUrl: String?
            let feedTitle: String?
            let feedLanguage: String?
            let chaptersUrl: String?
            let duration: Double?

            var episode: PodcastEpisode? {
                guard
                    let id,
                    let title, !title.isEmpty,
                    let audioURL = Self.httpURL(enclosureUrl),
                    let feedURL = Self.httpURL(feedUrl)
                else { return nil }

                return PodcastEpisode(
                    id: "podcastindex:\(feedId.map(String.init) ?? "feed"):\(id)",
                    title: title,
                    summary: description ?? "",
                    publishedAt: datePublished.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                    audioURL: audioURL,
                    artworkURL: Self.httpURL(image) ?? Self.httpURL(feedImage),
                    podcastTitle: feedTitle,
                    podcastFeedURL: feedURL,
                    durationSeconds: duration,
                    podcastLanguage: feedLanguage,
                    chaptersURL: Self.httpURL(chaptersUrl)
                )
            }

            private static func httpURL(_ value: String?) -> URL? {
                guard let value, let url = URL(string: value),
                      ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                      url.host != nil else { return nil }
                return url
            }
        }
    }

    private struct PodcastIndexCredentials {
        let key: String
        let secret: String

        init?(bundle: Bundle = .main) {
            guard
                let key = bundle.object(forInfoDictionaryKey: "PodcastIndexAPIKey") as? String,
                let secret = bundle.object(forInfoDictionaryKey: "PodcastIndexAPISecret") as? String,
                !key.isEmpty, !secret.isEmpty,
                !key.hasPrefix("$("), !secret.hasPrefix("$(")
            else { return nil }
            self.key = key
            self.secret = secret
        }
    }

    var podcastIndexConfigured: Bool { PodcastIndexCredentials() != nil }

    func search(_ query: String) async throws -> [Podcast] {
        if let credentials = PodcastIndexCredentials() {
            return try await searchPodcastIndex(query, credentials: credentials)
        }
        return try await searchApple(query)
    }

    func searchEpisodesByPerson(_ query: String) async throws -> [PodcastEpisode] {
        guard let credentials = PodcastIndexCredentials() else {
            throw PodcastCatalogError.personSearchUnavailable
        }
        var components = URLComponents(string: "https://api.podcastindex.org/api/1.0/search/byperson")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "max", value: "40")
        ]
        guard let url = components?.url else { throw PodcastCatalogError.invalidURL }
        let request = podcastIndexRequest(for: url, credentials: credentials)
        let (data, response) = try await PrivacyNetwork.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw PodcastCatalogError.unauthorized }
        guard status == 200 else { throw PodcastCatalogError.badResponse }
        return try JSONDecoder().decode(PodcastIndexPersonSearchResponse.self, from: data)
            .items.compactMap(\.episode)
    }

    func trendingPodcastIDs() async throws -> [Int]? {
        guard let credentials = PodcastIndexCredentials() else { return nil }
        var components = URLComponents(string: "https://api.podcastindex.org/api/1.0/podcasts/trending")
        components?.queryItems = [URLQueryItem(name: "max", value: "100")]
        guard let url = components?.url else { throw PodcastCatalogError.invalidURL }
        let request = podcastIndexRequest(for: url, credentials: credentials)
        let (data, response) = try await PrivacyNetwork.session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw PodcastCatalogError.badResponse }
        return try JSONDecoder().decode(PodcastIndexTrendingResponse.self, from: data).feeds.map(\.id)
    }

    func recommendedPodcasts() async throws -> [Podcast] {
        if let credentials = PodcastIndexCredentials() {
            do {
                var components = URLComponents(string: "https://api.podcastindex.org/api/1.0/podcasts/trending")
                components?.queryItems = [URLQueryItem(name: "max", value: "100")]
                guard let url = components?.url else { throw PodcastCatalogError.invalidURL }
                let request = podcastIndexRequest(for: url, credentials: credentials)
                let (data, response) = try await PrivacyNetwork.session.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    throw PodcastCatalogError.badResponse
                }
                let trending = try JSONDecoder().decode(PodcastIndexTrendingResponse.self, from: data).feeds.compactMap(\.podcast)
                if !trending.isEmpty { return trending }
            } catch {
                // Keep home discovery available through the no-key catalog if trending is unavailable.
            }
        }
        return try await searchApple("podcasts")
    }

    func about(for podcast: Podcast) async throws -> PodcastAboutInfo {
        guard let feedURL = podcast.feedURL else { throw PodcastCatalogError.missingFeed }
        let (data, response) = try await PrivacyNetwork.session.data(from: feedURL)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw PodcastCatalogError.feedUnavailable
        }
        let details = PodcastMetadataParser.parse(data)
        let episodes = PodcastFeedParser.parse(data, artworkURL: details.artworkURL ?? podcast.artworkURL, podcastTitle: details.title ?? podcast.title, podcastFeedURL: feedURL)
        let contributors = episodes.flatMap(\.people).filter {
            let role = $0.role.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return role == "host" || role == "producer"
        }
        var seen = Set<String>()
        let uniqueContributors = contributors.filter { seen.insert($0.id).inserted }
        let people = uniqueContributors.enumerated()
            .sorted { left, right in
                let leftRole = left.element.role.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let rightRole = right.element.role.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let leftPriority = leftRole == "host" ? 0 : 1
                let rightPriority = rightRole == "host" ? 0 : 1
                return leftPriority == rightPriority
                    ? left.offset < right.offset
                    : leftPriority < rightPriority
            }
            .map(\.element)
        return PodcastAboutInfo(
            author: details.author ?? podcast.author,
            description: details.summaryText,
            people: people
        )
    }

    func podcast(fromFeedURL url: URL) async throws -> Podcast {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""), let host = url.host else {
            throw PodcastCatalogError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("CASTR/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await PrivacyNetwork.session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw PodcastCatalogError.feedUnavailable
        }
        let details = PodcastMetadataParser.parse(data)
        let foundEpisodes = PodcastFeedParser.parse(data, artworkURL: details.artworkURL, podcastTitle: details.title ?? host, podcastFeedURL: url)
        guard foundEpisodes.contains(where: { $0.audioURL != nil }) else { throw PodcastCatalogError.feedUnavailable }
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let id = digest.prefix(4).reduce(0) { ($0 << 8) | Int($1) } & 0x7fffffff
        let fallbackTitle = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let title = details.title ?? fallbackTitle
        return Podcast(id: id, title: title, author: host, artworkURL: details.artworkURL, feedURL: url, episodeCount: foundEpisodes.count, catalogSource: .customRSS, language: details.language)
    }

    private func searchPodcastIndex(_ query: String, credentials: PodcastIndexCredentials) async throws -> [Podcast] {
        var components = URLComponents(string: "https://api.podcastindex.org/api/1.0/search/byterm")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "max", value: "40")
        ]
        guard let url = components?.url else { throw PodcastCatalogError.invalidURL }
        let request = podcastIndexRequest(for: url, credentials: credentials)

        let (data, response) = try await PrivacyNetwork.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw PodcastCatalogError.unauthorized }
        guard status == 200 else { throw PodcastCatalogError.badResponse }
        return try JSONDecoder().decode(PodcastIndexSearchResponse.self, from: data).feeds.compactMap(\.podcast)
    }

    private func podcastIndexRequest(for url: URL, credentials: PodcastIndexCredentials) -> URLRequest {
        let timestamp = String(Int(Date().timeIntervalSince1970))
        let signatureData = Data((credentials.key + credentials.secret + timestamp).utf8)
        let signature = Insecure.SHA1.hash(data: signatureData).map { String(format: "%02x", $0) }.joined()
        var request = URLRequest(url: url)
        request.setValue(credentials.key, forHTTPHeaderField: "X-Auth-Key")
        request.setValue(timestamp, forHTTPHeaderField: "X-Auth-Date")
        request.setValue(signature, forHTTPHeaderField: "Authorization")
        request.setValue("CASTR/1.0", forHTTPHeaderField: "User-Agent")
        return request
    }

    private func searchApple(_ query: String) async throws -> [Podcast] {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "entity", value: "podcast"),
            URLQueryItem(name: "limit", value: "25")
        ]
        guard let url = components?.url else { throw PodcastCatalogError.invalidURL }
        let (data, response) = try await PrivacyNetwork.session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw PodcastCatalogError.badResponse
        }
        return try JSONDecoder().decode(AppleSearchResponse.self, from: data).results
    }

    func episodes(for podcast: Podcast) async throws -> [PodcastEpisode] {
        guard let feedURL = podcast.feedURL else { throw PodcastCatalogError.missingFeed }
        var request = URLRequest(url: feedURL)
        request.setValue("CASTR/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await PrivacyNetwork.session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw PodcastCatalogError.feedUnavailable
        }
        return PodcastFeedParser.parse(data, artworkURL: podcast.artworkURL, podcastTitle: podcast.title, podcastFeedURL: feedURL)
    }

    func chapters(for episode: PodcastEpisode) async throws -> [PodcastChapter] {
        guard let url = episode.chaptersURL else { return [] }
        let data = try await metadataData(from: url)
        let document = try JSONDecoder().decode(PodcastChapterDocument.self, from: data)
        return document.chapters
            .filter { $0.startTime.isFinite && $0.startTime >= 0 && $0.isVisible }
            .sorted { $0.startTime < $1.startTime }
    }

    func transcript(for link: PodcastTranscriptLink) async throws -> String {
        let data = try await metadataData(from: link.url)
        guard let text = String(data: data, encoding: .utf8) else { throw PodcastCatalogError.feedUnavailable }
        return text
    }

    private func metadataData(from url: URL) async throws -> Data {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else {
            throw PodcastCatalogError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("CASTR/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await PrivacyNetwork.session.data(for: request)
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode),
              data.count <= 2_000_000 else { throw PodcastCatalogError.feedUnavailable }
        return data
    }
}

private struct PodcastPersonDraft {
    let role: String
    let group: String
    let profileURL: URL?
    let imageURL: URL?
}

private final class PodcastFeedParser: NSObject, XMLParserDelegate {
    private var items: [PodcastEpisode] = []
    private var trailers: [PodcastEpisode] = []
    private var trailerURL: URL?
    private var trailerPublishedAt: Date?
    private var fields: [String: String] = [:]
    private var defaultArtworkURL: URL?
    private var itemArtworkURL: URL?
    private var itemTranscripts: [PodcastTranscriptLink] = []
    private var itemChaptersURL: URL?
    private var defaultPeople: [PodcastPerson] = []
    private var itemPeople: [PodcastPerson] = []
    private var currentPerson: PodcastPersonDraft?
    private var podcastFeedURL: URL?
    private var activeElement: String?
    private var text = ""

    static func parse(_ data: Data, artworkURL: URL?, podcastTitle: String, podcastFeedURL: URL) -> [PodcastEpisode] {
        let parser = XMLParser(data: data)
        let delegate = PodcastFeedParser()
        delegate.defaultArtworkURL = artworkURL
        delegate.podcastFeedURL = podcastFeedURL
        delegate.artworkURL = artworkURL
        delegate.podcastTitle = podcastTitle
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate
        parser.parse()
        let newestTrailer = delegate.trailers.sorted {
            ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast)
        }.prefix(1)
        return Array(newestTrailer) + delegate.items
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = localName(elementName, qualifiedName: qName)
        if name == "trailer", !isInsideItem,
           let rawURL = attribute(named: "url", in: attributeDict),
           let url = publicURL(rawURL) {
            trailerURL = url
            trailerPublishedAt = attribute(named: "pubdate", in: attributeDict).flatMap(Self.dateFormatter.date(from:))
            captureElement = "trailer"
            captureText = ""
        }
        if name == "item" {
            fields = [:]
            itemArtworkURL = nil
            itemTranscripts = []
            itemChaptersURL = nil
            itemPeople = []
            isInsideItem = true
        }
        if name == "person" {
            currentPerson = PodcastPersonDraft(
                role: attribute(named: "role", in: attributeDict) ?? "host",
                group: attribute(named: "group", in: attributeDict) ?? "cast",
                profileURL: attribute(named: "href", in: attributeDict).flatMap(publicURL),
                imageURL: attribute(named: "img", in: attributeDict).flatMap(publicURL)
            )
            captureElement = "person"
            captureText = ""
        }
        if name == "transcript", isInsideItem,
           let rawURL = attribute(named: "url", in: attributeDict),
           let url = publicURL(rawURL),
           let mimeType = attribute(named: "type", in: attributeDict) {
            itemTranscripts.append(PodcastTranscriptLink(
                url: url,
                mimeType: mimeType,
                language: attribute(named: "language", in: attributeDict),
                relation: attribute(named: "rel", in: attributeDict)
            ))
        }
        if name == "chapters", isInsideItem,
           let rawURL = attribute(named: "url", in: attributeDict) {
            itemChaptersURL = publicURL(rawURL)
        }
        if name == "image", isInsideItem, let href = attributeDict["href"] ?? attributeDict["url"] {
            itemArtworkURL = URL(string: href)
        }
        if name == "url", isInsideItem, itemArtworkURL == nil {
            captureElement = "episodeImageURL"
            captureText = ""
        }
        if name == "enclosure", isInsideItem {
            fields["audioURL"] = attributeDict["url"] ?? ""
        }
        if isInsideItem, ["title", "description", "summary", "pubDate", "duration"].contains(name) {
            captureElement = name
            captureText = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if captureElement != nil { captureText += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = localName(elementName, qualifiedName: qName)
        if name == captureElement {
            if name == "person", let currentPerson {
                let personName = captureText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !personName.isEmpty {
                    let person = PodcastPerson(
                        name: String(personName.prefix(128)),
                        role: currentPerson.role,
                        group: currentPerson.group,
                        profileURL: currentPerson.profileURL,
                        imageURL: currentPerson.imageURL
                    )
                    if isInsideItem {
                        itemPeople.append(person)
                    } else {
                        defaultPeople.append(person)
                    }
                }
                self.currentPerson = nil
            } else if name == "episodeImageURL" {
                itemArtworkURL = URL(string: captureText.trimmingCharacters(in: .whitespacesAndNewlines))
            } else if name == "trailer", let trailerURL {
                let title = String(captureText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(128))
                if !title.isEmpty {
                    trailers.append(PodcastEpisode(
                        id: "trailer-\(trailerURL.absoluteString)",
                        title: title,
                        summary: "Sendungstrailer",
                        publishedAt: trailerPublishedAt,
                        audioURL: trailerURL,
                        artworkURL: defaultArtworkURL,
                        podcastTitle: podcastTitle,
                        podcastFeedURL: podcastFeedURL,
                        isTrailer: true
                    ))
                }
                self.trailerURL = nil
                self.trailerPublishedAt = nil
            } else {
                fields[name] = captureText
            }
            captureElement = nil
            captureText = ""
        }
        if name == "item" {
            let title = fields["title"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Neue Episode"
            let audioURL = URL(string: fields["audioURL"] ?? "")
            let date = fields["pubDate"].flatMap { Self.dateFormatter.date(from: $0) }
            let id = fields["audioURL"].flatMap { $0.isEmpty ? nil : $0 } ?? "\(title)-\(items.count)"
            let summary = fields["description"] ?? fields["summary"] ?? ""
            items.append(PodcastEpisode(id: id, title: title, summary: summary, publishedAt: date, audioURL: audioURL, artworkURL: itemArtworkURL ?? defaultArtworkURL, podcastTitle: podcastTitle, podcastFeedURL: podcastFeedURL, durationSeconds: Self.parseDuration(fields["duration"]), transcripts: itemTranscripts, chaptersURL: itemChaptersURL, inlineChapters: PodcastTimestampParser.chapters(in: summary), people: itemPeople.isEmpty ? defaultPeople : itemPeople))
            fields = [:]
            itemTranscripts = []
            itemChaptersURL = nil
            itemPeople = []
            isInsideItem = false
        }
    }

    private func localName(_ elementName: String, qualifiedName: String?) -> String {
        (qualifiedName ?? elementName).split(separator: ":").last.map(String.init) ?? elementName
    }

    private static func parseDuration(_ value: String?) -> Double? {
        guard let value else { return nil }
        let parts = value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        let numbers = parts.compactMap { Double(String($0)) }
        guard (1...3).contains(parts.count), numbers.count == parts.count else { return nil }
        let seconds = numbers.reduce(0) { $0 * 60 + $1 }
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }

    private func attribute(named name: String, in attributes: [String: String]) -> String? {
        attributes.first { localName($0.key, qualifiedName: nil).caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    private func publicURL(_ rawValue: String) -> URL? {
        guard let base = podcastFeedURL,
              let url = URL(string: rawValue, relativeTo: base)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else { return nil }
        return url
    }

    private var isInsideItem = false
    private var captureElement: String?
    private var captureText = ""
    private var artworkURL: URL?
    private var podcastTitle: String?

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return formatter
    }()
}

private final class PodcastMetadataParser: NSObject, XMLParserDelegate {
    private var isInChannel = false
    private var isInImage = false
    private var isInItem = false
    private var capturing: String?
    private var capturedText = ""
    private(set) var title: String?
    private(set) var author: String?
    private(set) var summaryText: String?
    private(set) var artworkURL: URL?
    private(set) var language: String?

    static func parse(_ data: Data) -> PodcastMetadataParser {
        let parser = XMLParser(data: data)
        let delegate = PodcastMetadataParser()
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate
        parser.parse()
        return delegate
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributesDict: [String: String] = [:]) {
        let name = (qName ?? elementName).split(separator: ":").last.map(String.init) ?? elementName
        if name == "item" || name == "entry" { isInItem = true }
        guard !isInItem else { return }
        if name == "channel" || name == "feed" {
            isInChannel = true
            if language == nil,
               let value = attributesDict.first(where: {
                   let key = $0.key.lowercased()
                   return key == "xml:lang" || key == "lang"
               })?.value.trimmingCharacters(in: .whitespacesAndNewlines),
               !value.isEmpty {
                language = value
            }
        }
        if name == "image", isInChannel {
            isInImage = true
            if let href = attributesDict["href"] ?? attributesDict["url"] { artworkURL = URL(string: href) }
        }
        if name == "title", isInChannel, title == nil { capturing = "title"; capturedText = "" }
        if ["author", "creator"].contains(name), isInChannel, author == nil { capturing = "author"; capturedText = "" }
        if ["description", "summary"].contains(name), isInChannel, summaryText == nil { capturing = "description"; capturedText = "" }
        if name == "language", isInChannel { capturing = "language"; capturedText = "" }
        if name == "url", isInImage { capturing = "artwork"; capturedText = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturing != nil { capturedText += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = (qName ?? elementName).split(separator: ":").last.map(String.init) ?? elementName
        if name == "item" || name == "entry" { isInItem = false }
        if name == capturing {
            let value = capturedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if capturing == "title" { title = value }
            if capturing == "author" { author = value }
            if capturing == "description" { summaryText = value }
            if capturing == "language" { language = value }
            capturing = nil
        } else if name == "url", capturing == "artwork" {
            artworkURL = URL(string: capturedText.trimmingCharacters(in: .whitespacesAndNewlines))
            capturing = nil
        }
        if name == "image" { isInImage = false }
        if name == "channel" || name == "feed" { isInChannel = false }
    }
}
