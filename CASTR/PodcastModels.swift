import Foundation

enum PodcastCatalogSource: String, Codable {
    case apple
    case podcastIndex
    case featured
    case customRSS
    case opml
}

struct Podcast: Codable, Identifiable, Hashable {
    let catalogID: Int
    let catalogSource: PodcastCatalogSource
    let title: String
    let author: String
    let artworkURL: URL?
    let feedURL: URL?
    let episodeCount: Int
    let language: String?

    var id: String { "\(catalogSource.rawValue):\(catalogID)" }

    enum CodingKeys: String, CodingKey {
        case catalogID = "collectionId"
        case catalogSource
        case title = "collectionName"
        case author = "artistName"
        case artwork = "artworkUrl600"
        case feedURL = "feedUrl"
        case episodeCount = "trackCount"
        case language
    }

    init(id: Int, title: String, author: String, artworkURL: URL?, feedURL: URL?, episodeCount: Int, catalogSource: PodcastCatalogSource = .apple, language: String? = nil) {
        catalogID = id
        self.catalogSource = catalogSource
        self.title = title
        self.author = author
        self.artworkURL = artworkURL
        self.feedURL = feedURL
        self.episodeCount = episodeCount
        self.language = language
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        catalogID = try values.decode(Int.self, forKey: .catalogID)
        catalogSource = try values.decodeIfPresent(PodcastCatalogSource.self, forKey: .catalogSource) ?? .apple
        title = try values.decode(String.self, forKey: .title)
        author = try values.decodeIfPresent(String.self, forKey: .author) ?? "Unbekannter Podcast"
        artworkURL = URL(string: try values.decodeIfPresent(String.self, forKey: .artwork) ?? "")
        feedURL = URL(string: try values.decodeIfPresent(String.self, forKey: .feedURL) ?? "")
        episodeCount = try values.decodeIfPresent(Int.self, forKey: .episodeCount) ?? 0
        language = try values.decodeIfPresent(String.self, forKey: .language)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(catalogID, forKey: .catalogID)
        try values.encode(catalogSource, forKey: .catalogSource)
        try values.encode(title, forKey: .title)
        try values.encode(author, forKey: .author)
        try values.encode(artworkURL?.absoluteString, forKey: .artwork)
        try values.encode(feedURL?.absoluteString, forKey: .feedURL)
        try values.encode(episodeCount, forKey: .episodeCount)
        try values.encodeIfPresent(language, forKey: .language)
    }
}

struct PodcastEpisode: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let publishedAt: Date?
    let audioURL: URL?
    let artworkURL: URL?
    let podcastTitle: String?
    let podcastFeedURL: URL?
    var durationSeconds: Double? = nil
    var podcastLanguage: String? = nil
    var transcripts: [PodcastTranscriptLink] = []
    var chaptersURL: URL?
    var inlineChapters: [PodcastChapter] = []
    var people: [PodcastPerson] = []
    var isTrailer = false

    init(id: String, title: String, summary: String, publishedAt: Date?, audioURL: URL?, artworkURL: URL? = nil, podcastTitle: String? = nil, podcastFeedURL: URL? = nil, durationSeconds: Double? = nil, podcastLanguage: String? = nil, transcripts: [PodcastTranscriptLink] = [], chaptersURL: URL? = nil, inlineChapters: [PodcastChapter] = [], people: [PodcastPerson] = [], isTrailer: Bool = false) {
        self.id = id
        self.title = title
        self.summary = summary
        self.publishedAt = publishedAt
        self.audioURL = audioURL
        self.artworkURL = artworkURL
        self.podcastTitle = podcastTitle
        self.podcastFeedURL = podcastFeedURL
        self.durationSeconds = durationSeconds.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        self.podcastLanguage = podcastLanguage
        self.transcripts = transcripts
        self.chaptersURL = chaptersURL
        self.inlineChapters = inlineChapters
        self.people = people
        self.isTrailer = isTrailer
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, summary, publishedAt, audioURL, artworkURL, podcastTitle, podcastFeedURL, durationSeconds, podcastLanguage, transcripts, chaptersURL, inlineChapters, people, isTrailer
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        summary = try values.decode(String.self, forKey: .summary)
        publishedAt = try values.decodeIfPresent(Date.self, forKey: .publishedAt)
        audioURL = try values.decodeIfPresent(URL.self, forKey: .audioURL)
        artworkURL = try values.decodeIfPresent(URL.self, forKey: .artworkURL)
        podcastTitle = try values.decodeIfPresent(String.self, forKey: .podcastTitle)
        podcastFeedURL = try values.decodeIfPresent(URL.self, forKey: .podcastFeedURL)
        durationSeconds = try values.decodeIfPresent(Double.self, forKey: .durationSeconds)
            .flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        podcastLanguage = try values.decodeIfPresent(String.self, forKey: .podcastLanguage)
        transcripts = try values.decodeIfPresent([PodcastTranscriptLink].self, forKey: .transcripts) ?? []
        chaptersURL = try values.decodeIfPresent(URL.self, forKey: .chaptersURL)
        inlineChapters = try values.decodeIfPresent([PodcastChapter].self, forKey: .inlineChapters) ?? []
        people = try values.decodeIfPresent([PodcastPerson].self, forKey: .people) ?? []
        isTrailer = try values.decodeIfPresent(Bool.self, forKey: .isTrailer) ?? false
    }
}

struct PodcastPerson: Codable, Hashable, Identifiable {
    let name: String
    let role: String
    let group: String
    let profileURL: URL?
    let imageURL: URL?

    var id: String { "\(name)|\(role)|\(group)|\(profileURL?.absoluteString ?? "")" }
}

struct PodcastAboutInfo {
    let author: String
    let description: String?
    let people: [PodcastPerson]
}

struct PodcastTranscriptLink: Codable, Hashable, Identifiable {
    let url: URL
    let mimeType: String
    let language: String?
    let relation: String?

    var id: String { "\(url.absoluteString)|\(mimeType)|\(language ?? "")" }
}

struct PodcastChapter: Codable, Hashable, Identifiable {
    let startTime: Double
    let title: String?
    let image: URL?
    let url: URL?
    let toc: Bool?

    var id: String { "\(startTime)|\(title ?? "")" }
    var isVisible: Bool { toc != false }

    enum CodingKeys: String, CodingKey {
        case startTime, title, toc
        case image = "img"
        case url
    }
}

struct PodcastChapterDocument: Decodable {
    let chapters: [PodcastChapter]
}

enum PodcastTimestampParser {
    static func chapters(in summary: String) -> [PodcastChapter] {
        let plainText = summary
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&#39;", with: "'", options: .caseInsensitive)
            .replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
        let heading = plainText.range(of: #"(?:time\s*)?stamps?\s*:"#, options: [.regularExpression, .caseInsensitive])
        guard let heading else { return [] }
        let timestampText = String(plainText[heading.upperBound...])
        guard let regex = try? NSRegularExpression(pattern: #"(?:\d{1,2}:)?\d{1,2}:\d{2}"#) else { return [] }
        let nsText = timestampText as NSString
        let matches = regex.matches(in: timestampText, range: NSRange(location: 0, length: nsText.length))
        return matches.enumerated().compactMap { index, match in
            let token = nsText.substring(with: match.range)
            let timeParts = token.split(separator: ":").compactMap { Double($0) }
            guard !timeParts.isEmpty else { return nil }
            let seconds = timeParts.reduce(0) { $0 * 60 + $1 }
            let nextStart = index + 1 < matches.count ? matches[index + 1].range.location : nsText.length
            let titleRange = NSRange(location: NSMaxRange(match.range), length: max(0, nextStart - NSMaxRange(match.range)))
            let title = nsText.substring(with: titleRange)
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-–—:|·")))
            guard seconds.isFinite, !title.isEmpty else { return nil }
            return PodcastChapter(startTime: seconds, title: title, image: nil, url: nil, toc: true)
        }
    }
}

enum PodcastOPML {
    static func parse(_ data: Data) -> [Podcast] {
        let delegate = OPMLFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else { return [] }
        var seen = Set<String>()
        return delegate.feeds.compactMap { title, feedString in
            guard let feedURL = URL(string: feedString),
                  ["http", "https"].contains(feedURL.scheme?.lowercased() ?? ""),
                  feedURL.host != nil,
                  seen.insert(feedURL.absoluteString).inserted else { return nil }
            let stableID = feedURL.absoluteString.unicodeScalars.reduce(UInt32(2_166_136_261)) {
                ($0 ^ UInt32($1.value)) &* 16_777_619
            }
            return Podcast(
                id: Int(stableID & 0x7fff_ffff),
                title: title.isEmpty ? (feedURL.host ?? "Podcast") : title,
                author: "OPML-Import",
                artworkURL: nil,
                feedURL: feedURL,
                episodeCount: 0,
                catalogSource: .opml
            )
        }
    }

    static func export(_ podcasts: [Podcast]) -> Data {
        let outlines = podcasts.compactMap { podcast -> String? in
            guard let feedURL = podcast.feedURL else { return nil }
            return "    <outline text=\"\(escape(podcast.title))\" title=\"\(escape(podcast.title))\" type=\"rss\" xmlUrl=\"\(escape(feedURL.absoluteString))\"/>"
        }.joined(separator: "\n")
        let document = """
        <?xml version="1.0" encoding="UTF-8"?>
        <opml version="2.0">
          <head><title>CASTR Mediathek</title></head>
          <body>
        \(outlines)
          </body>
        </opml>
        """
        return Data(document.utf8)
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

private final class OPMLFeedParser: NSObject, XMLParserDelegate {
    private(set) var feeds: [(String, String)] = []

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        guard elementName.lowercased().hasSuffix("outline"),
              let feedURL = attributes.first(where: { $0.key.lowercased() == "xmlurl" })?.value else { return }
        let title = attributes.first(where: { $0.key.lowercased() == "title" })?.value
            ?? attributes.first(where: { $0.key.lowercased() == "text" })?.value
            ?? ""
        feeds.append((title, feedURL))
    }
}
