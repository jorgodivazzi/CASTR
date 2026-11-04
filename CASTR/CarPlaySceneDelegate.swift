import AVFoundation
import CarPlay
import UIKit

final class CASTRAppDelegate: NSObject, UIApplicationDelegate {}

final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    @MainActor
    private var interfaceController: CPInterfaceController?
    private let catalog = PodcastCatalog()

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        MainActor.assumeIsolated {
            self.interfaceController = interfaceController
            self.showHome()
        }
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        MainActor.assumeIsolated { self.interfaceController = nil }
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
                    item.handler = { [weak self] _, completion in
                        completion()
                        Task { @MainActor in self?.play(services.downloads.playable(saved)) }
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
                headerImage: UIImage(named: "CASTRMark"),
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
