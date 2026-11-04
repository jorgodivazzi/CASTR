import AVFoundation
import CarPlay
import ImageIO
import UIKit

final class CASTRAppDelegate: NSObject, UIApplicationDelegate {}

final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private static let artworkImageCache = NSCache<NSURL, UIImage>()

    @MainActor
    private var interfaceController: CPInterfaceController?
    private let catalog = PodcastCatalog()

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.interfaceController = interfaceController
            self.showHome()
        }
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        Task { @MainActor [weak self] in
            self?.interfaceController = nil
        }
    }

    @MainActor
    private func showHome() {
        let services = CASTRServices.shared
        var sections: [CPListSection] = []
        let resumableEpisode = services.playback.hasResumableEpisode ? services.playback.currentEpisode : nil

        if let episode = resumableEpisode, episode.audioURL != nil {
            let savedCopy = services.downloads.episodes.first { $0.id == episode.id }
            let playable = savedCopy.map { services.downloads.playable($0) } ?? episode
            let position = Self.timeLabel(services.playback.progress)
            let duration = services.playback.duration > 0
                ? " / \(Self.timeLabel(services.playback.duration))"
                : ""
            let detail = [episode.podcastTitle, "\(position)\(duration)"]
                .compactMap { $0 }
                .joined(separator: " · ")
            let item = CPListItem(text: episode.title, detailText: detail)
            loadArtwork(episode.artworkURL ?? podcastArtworkURL(for: episode), into: item)
            item.handler = { [weak self] _, completion in
                completion()
                Task { @MainActor in self?.play(playable) }
            }
            sections.append(CPListSection(items: [item], header: "Weiterhören", sectionIndexTitle: nil))
        }

        var remainingItemCount = CPListTemplate.maximumItemCount - sections.reduce(0) { $0 + $1.items.count }
        if !services.downloads.episodes.isEmpty, remainingItemCount > 0 {
            let offlineItems = services.downloads.episodes
                .filter { $0.id != resumableEpisode?.id }
                .prefix(min(30, remainingItemCount))
                .map { saved -> CPListItem in
                    let item = CPListItem(text: saved.title, detailText: saved.podcastTitle ?? "Offline")
                    let playable = services.downloads.playable(saved)
                    loadArtwork(saved.artworkURL ?? podcastArtworkURL(for: playable), into: item)
                    item.handler = { [weak self] _, completion in
                        completion()
                        Task { @MainActor in self?.play(playable) }
                    }
                    return item
                }
            if !offlineItems.isEmpty {
                sections.append(CPListSection(items: Array(offlineItems), header: "Offline gespeichert", sectionIndexTitle: nil))
                remainingItemCount -= offlineItems.count
            }
        }

        let podcasts = services.library.podcasts.isEmpty ? catalog.featuredPodcasts : services.library.podcasts
        let podcastItems = podcasts.prefix(max(0, remainingItemCount)).map { podcast -> CPListItem in
            let item = CPListItem(text: podcast.title, detailText: podcast.author)
            loadArtwork(podcast.artworkURL, into: item)
            item.handler = { [weak self] _, completion in
                Task { @MainActor in
                    await self?.showEpisodes(for: podcast)
                    completion()
                }
            }
            return item
        }
        if !podcastItems.isEmpty {
            sections.append(CPListSection(items: Array(podcastItems), header: "Podcasts", sectionIndexTitle: nil))
        }
        if let firstSection = sections.first {
            sections[0] = CPListSection(
                items: firstSection.items,
                header: firstSection.header ?? "CASTR",
                headerSubtitle: firstSection.headerSubtitle,
                headerImage: nil,
                headerButton: nil,
                sectionIndexTitle: firstSection.sectionIndexTitle
            )
        }
        let root = CPListTemplate(
            title: "CASTR",
            sections: Array(sections.prefix(CPListTemplate.maximumSectionCount))
        )
        interfaceController?.setRootTemplate(root, animated: true, completion: nil)
    }

    @MainActor
    private func showEpisodes(for podcast: Podcast) async {
        guard let interfaceController else { return }
        do {
            let episodes = try await catalog.episodes(for: podcast).filter { !$0.isTrailer }
            let rows = episodes.prefix(CPListTemplate.maximumItemCount).map { episode -> CPListItem in
                let item = CPListItem(text: episode.title, detailText: podcast.title)
                loadArtwork(episode.artworkURL ?? podcast.artworkURL, into: item)
                item.handler = { [weak self] _, completion in
                    completion()
                    Task { @MainActor in self?.play(episode) }
                }
                return item
            }
            let availableRows = rows.isEmpty
                ? [Self.disabledStatusItem("Derzeit keine Folgen verfügbar")]
                : Array(rows)
            let list = CPListTemplate(title: podcast.title, sections: [CPListSection(items: availableRows, header: nil, sectionIndexTitle: nil)])
            interfaceController.pushTemplate(list, animated: true, completion: nil)
        } catch {
            let item = Self.disabledStatusItem("Folgen gerade nicht verfügbar")
            let list = CPListTemplate(title: podcast.title, sections: [CPListSection(items: [item], header: nil, sectionIndexTitle: nil)])
            interfaceController.pushTemplate(list, animated: true, completion: nil)
        }
    }

    @MainActor
    private func play(_ episode: PodcastEpisode) {
        CASTRServices.shared.playback.play(episode)
        interfaceController?.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
    }

    @MainActor
    private func loadArtwork(_ url: URL?, into item: CPListItem) {
        guard let url else { return }
        let cacheKey = url as NSURL
        if let cached = Self.artworkImageCache.object(forKey: cacheKey) {
            item.setImage(cached)
            return
        }

        Task { @MainActor [weak self, weak item] in
            guard let self,
                  let data = try? await PrivacyNetwork.artworkData(from: url),
                  let image = Self.carPlayThumbnail(
                    from: data,
                    displayScale: self.interfaceController?.carTraitCollection.displayScale ?? 2
                  ) else { return }
            Self.artworkImageCache.setObject(image, forKey: cacheKey)
            item?.setImage(image)
        }
    }

    @MainActor
    private func podcastArtworkURL(for episode: PodcastEpisode) -> URL? {
        let podcasts = CASTRServices.shared.library.podcasts + catalog.featuredPodcasts
        if let feedURL = episode.podcastFeedURL,
           let match = podcasts.first(where: { $0.feedURL == feedURL }) {
            return match.artworkURL
        }
        return podcasts.first(where: { $0.title == episode.podcastTitle })?.artworkURL
    }

    private static func carPlayThumbnail(from data: Data, displayScale: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let maxPoints = max(CPListItem.maximumImageSize.width, CPListItem.maximumImageSize.height)
        let maxPixelSize = Int((maxPoints * max(displayScale, 1)).rounded(.up))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: thumbnail, scale: max(displayScale, 1), orientation: .up)
    }

    private static func disabledStatusItem(_ title: String) -> CPListItem {
        let item = CPListItem(text: title, detailText: nil)
        item.isEnabled = false
        return item
    }

    private static func timeLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.isFinite ? seconds : 0))
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let remainder = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, remainder)
            : String(format: "%d:%02d", minutes, remainder)
    }
}
