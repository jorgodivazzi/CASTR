import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AVKit
import ThinkingOrbsKit
import BorderBeamKit

enum CASTRBrandPalette {
    static let lavender = Color(red: 198.0 / 255.0, green: 166.0 / 255.0, blue: 194.0 / 255.0)
    static let uiLavender = UIColor(red: 198.0 / 255.0, green: 166.0 / 255.0, blue: 194.0 / 255.0, alpha: 1)
}

private struct CASTRWordmark: View {
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 35

    private let markColor = CASTRBrandPalette.lavender

    private var wordmarkFontSize: CGFloat { CASTRBrandMetrics.wordmarkFontSize(for: size) }
    private var markFontSize: CGFloat { CASTRBrandMetrics.cFontSize(for: size) }
    private var glyphHeight: CGFloat { CASTRBrandMetrics.glyphHeight(for: size) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("\u{E000}")
                .font(.custom("CASTRSignal-Regular", fixedSize: markFontSize))
                .offset(y: wordmarkFontSize * CASTRBrandMetrics.cBaselineAdjustmentEm)
                .foregroundStyle(markColor)
            Text("ASTR")
                .font(.system(size: wordmarkFontSize, weight: .regular, design: .rounded))
                .tracking(size * 0.025)
                .foregroundStyle(.primary)
        }
        .offset(y: -wordmarkFontSize * CASTRBrandMetrics.glyphTopInLineEm)
        .frame(height: glyphHeight, alignment: .top)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("CASTR")
    }
}

struct CASTRTabView: View {
    @EnvironmentObject private var library: PodcastLibraryStore
    @State private var selectedTab: CASTRTab = .discover

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { DiscoverView() }
                .tabItem { Label("Entdecken", systemImage: "sparkle.magnifyingglass") }
                .tag(CASTRTab.discover)
            if !library.podcasts.isEmpty {
                NavigationStack { LatestEpisodesView() }
                    .tabItem { Label("Neu", systemImage: "sparkles") }
                    .tag(CASTRTab.latest)
            }
            NavigationStack { LibraryView() }
                .tabItem { Label("Mediathek", systemImage: "square.stack") }
                .tag(CASTRTab.library)
        }
        .overlay(alignment: .bottom) { MiniPlayerOverlay() }
        .onChange(of: library.podcasts.isEmpty) { _, isEmpty in
            if isEmpty, selectedTab == .latest { selectedTab = .discover }
        }
    }

}

private enum CASTRTab: Hashable {
    case discover
    case latest
    case library
}

private struct MiniPlayerOverlay: View {
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var presentedEpisode: PodcastEpisode?

    var body: some View {
        Group {
            if playback.shouldShowResumePlayer, let episode = playback.currentEpisode {
                ZStack {
                    miniPlayerSurface
                        .allowsHitTesting(false)

                    HStack(spacing: 8) {
                        Button { presentedEpisode = episode } label: {
                            HStack(spacing: 10) {
                                ArtworkView(url: episode.artworkURL, size: 42)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(episode.title)
                                        .font(.subheadline.weight(.semibold)).lineLimit(2)
                                    HStack(spacing: 4) {
                                        MiniPlayerMarqueeText(text: episode.podcastTitle ?? "CASTR")
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        if playback.effectiveDuration > 0 {
                                            Text("noch \(playerTime(max(0, playback.effectiveDuration - playback.progress)))")
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                                .offset(x: 4)
                                        }
                                    }
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                }
                                .padding(.bottom, 3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Button { playback.togglePlayback() } label: {
                            MiniPlayerPlaybackControl(
                                isPlaying: playback.isPlaying,
                                isBuffering: playback.isBuffering,
                                showsConnectingOrb: playback.shouldShowConnectingOrb,
                                reduceMotion: reduceMotion
                            )
                            .allowsHitTesting(false)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 4)
                        .accessibilityLabel(miniPlayerPlaybackLabel)
                    }
                    .padding(.horizontal, 9)
                }
                .frame(height: 60)
                .padding(.horizontal, 12)
                .padding(.bottom, 58)
                .shadow(color: .black.opacity(0.24), radius: 14, y: 6)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .sheet(item: $presentedEpisode) {
                    FullPlayerView(episode: $0)
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                }
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 1), value: playback.currentEpisode?.id)
        .animation(.spring(response: 0.32, dampingFraction: 1), value: playback.shouldShowResumePlayer)
    }

    private var miniPlayerPlaybackLabel: String {
        if playback.playbackHasFailed { return "Verbindung erneut herstellen" }
        return playback.isPlaying ? "Wiedergabe pausieren" : "Wiedergabe fortsetzen"
    }

    @ViewBuilder
    private var miniPlayerSurface: some View {
#if compiler(>=6.2)
        if #available(iOS 26, *) {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(.clear)
                .glassEffect(.regular.tint(CASTRBrandPalette.lavender.opacity(0.08)), in: .rect(cornerRadius: 17))
        } else {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .strokeBorder(.white.opacity(0.1), lineWidth: 1)
                }
        }
#else
        RoundedRectangle(cornerRadius: 17, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(.white.opacity(0.1), lineWidth: 1)
            }
#endif
    }

    private func playerTime(_ seconds: Double) -> String {
        let value = max(0, Int(seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

private enum PodcastSearchSort: String, CaseIterable, Identifiable {
    case catalog = "Katalog"
    case popularity = "Beliebt"

    var id: Self { self }
}

private enum PodcastSearchMode: String, CaseIterable, Identifiable {
    case podcasts = "Podcasts"
    case people = "Personen"

    var id: Self { self }
}

private struct DiscoverView: View {
    @EnvironmentObject private var library: PodcastLibraryStore
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @AppStorage("castr.home.showContinueListening") private var showContinueListening = true
    @AppStorage("castr.home.showRecentlyPlayed") private var showRecentlyPlayed = true
    @AppStorage("castr.home.showPodcastSuggestions") private var showPodcastSuggestions = true
    @AppStorage("castr.priceTicker.enabled") private var showPriceTicker = true
    @AppStorage("castr.priceTicker.firstRunChoiceMade") private var priceTickerChoiceMade = false
    @AppStorage("castr.priceTicker.asset") private var priceTickerAsset = CryptoAsset.bitcoin.rawValue
    @AppStorage("castr.priceTicker.currency") private var priceTickerCurrency = CryptoFiat.eur.rawValue
    @AppStorage("castr.priceTicker.customAPI.enabled") private var useCustomPriceAPI = false
    @State private var showPricePromptPreview = false
    @State private var query = ""
    @State private var results: [Podcast] = []
    @State private var personResults: [PodcastEpisode] = []
    @State private var searchMode: PodcastSearchMode = .podcasts
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var selectedPodcast: Podcast?
    @State private var searchSort: PodcastSearchSort = .catalog
    @State private var trendingPodcastIDs: [Int] = []
    @State private var popularityError: String?
    @State private var searchGeneration = 0
    @State private var lastPodcastSearchTerm = ""
    @State private var lastPersonSearchTerm = ""
    @State private var homeRecommendations: [Podcast] = []
    @State private var shuffledHomeRecommendations: [Podcast] = []
    @State private var isLoadingHomeRecommendations = false
    @FocusState private var searchIsFocused: Bool
    private let catalog = PodcastCatalog()

    private var sortedCatalogResults: [Podcast] {
        guard searchSort == .popularity, !trendingPodcastIDs.isEmpty else { return results }
        let ranks = Dictionary(uniqueKeysWithValues: trendingPodcastIDs.enumerated().map { ($0.element, $0.offset) })
        return results.enumerated().sorted { left, right in
            let leftRank = ranks[left.element.catalogID]
            let rightRank = ranks[right.element.catalogID]
            if let leftRank, let rightRank, leftRank != rightRank { return leftRank < rightRank }
            if leftRank != nil { return true }
            if rightRank != nil { return false }
            return left.offset < right.offset
        }.map(\.element)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasActiveQuery: Bool { !trimmedQuery.isEmpty }
    private var searchTaskID: String { "\(searchMode.rawValue)|\(query)|\(catalog.podcastIndexConfigured)" }
    private var recommendationRequestKey: String {
        library.podcasts.map(\.id).sorted().joined(separator: "|")
    }

    private var rssSuggestions: [Podcast] {
        let tokens = trimmedQuery.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !tokens.isEmpty, !trimmedQuery.contains("://") else { return [] }
        return catalog.featuredPodcasts.filter { podcast in
            let text = "\(podcast.title) \(podcast.author)".lowercased()
            return !library.contains(podcast)
                && tokens.contains { $0.count > 2 && text.contains($0) }
                && !results.contains { $0.feedURL == podcast.feedURL }
        }
    }

    private var visibleHomeRecommendations: [Podcast] {
        let fixed = catalog.featuredPodcasts.filter { !library.contains($0) }
        var seen = Set<String>()
        let candidates: [Podcast]
        if canShuffleHomeRecommendations {
            candidates = shuffledHomeRecommendations + homeRecommendations.filter {
                !library.contains($0) && !catalog.featuredPodcasts.contains($0)
            }
        } else {
            candidates = fixed + homeRecommendations.filter { !library.contains($0) }
        }
        return Array(candidates.filter { podcast in
            let key = recommendationKey(podcast)
            return seen.insert(key).inserted
        }.prefix(3))
    }

    private var canShuffleHomeRecommendations: Bool {
        catalog.featuredPodcasts.filter { library.contains($0) }.count >= 2
    }

    private func recommendationKey(_ podcast: Podcast) -> String {
        podcast.feedURL?.absoluteString ?? podcast.id
    }

    private var recentEpisodeCards: [PodcastEpisode] {
        let currentID = playback.shouldShowResumePlayer ? playback.currentEpisode?.id : nil
        return Array(playback.recentEpisodes.filter { $0.id != currentID }.prefix(5))
    }

    @ViewBuilder
    private var activeSearchResults: some View {
        if searchMode == .podcasts {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("ERGEBNISSE").font(.system(size: 10, weight: .bold)).tracking(1.8).foregroundStyle(.secondary)
                    Spacer()
                    if results.contains(where: { $0.catalogSource == .podcastIndex }) {
                        Menu {
                            Button { searchSort = .catalog } label: {
                                if searchSort == .catalog { Label("Katalog-Reihenfolge", systemImage: "checkmark") }
                                else { Text("Katalog-Reihenfolge") }
                            }
                            Button { Task { await sortByPopularity() } } label: {
                                if searchSort == .popularity { Label("Beliebtheit im Podcast Index", systemImage: "checkmark") }
                                else { Label("Beliebtheit im Podcast Index", systemImage: "chart.line.uptrend.xyaxis") }
                            }
                        } label: {
                            Label(searchSort.rawValue, systemImage: "arrow.up.arrow.down")
                                .font(.caption.weight(.medium))
                        }
                        .accessibilityLabel("Suchergebnisse sortieren")
                    }
                }

                if let popularityError {
                    Text(popularityError).font(.caption).foregroundStyle(.secondary)
                }
                if let errorMessage {
                    ContentUnavailableView("Keine Podcasts gefunden", systemImage: "magnifyingglass", description: Text(errorMessage))
                        .frame(maxWidth: .infinity)
                } else if results.isEmpty && rssSuggestions.isEmpty && !isSearching {
                    ContentUnavailableView("Keine Podcasts gefunden", systemImage: "magnifyingglass", description: Text("Versuche einen anderen Suchbegriff oder füge eine RSS-Adresse ein."))
                        .frame(maxWidth: .infinity)
                }

                ForEach(sortedCatalogResults) { podcast in
                    PodcastRow(podcast: podcast, isSaved: library.contains(podcast)) {
                        selectedPodcast = podcast
                    } save: {
                        library.toggle(podcast)
                    }
                }

                if !rssSuggestions.isEmpty {
                    Text("RSS-VORSCHLÄGE").font(.system(size: 10, weight: .bold)).tracking(1.8).foregroundStyle(.secondary).padding(.top, 6)
                    ForEach(rssSuggestions) { podcast in
                        PodcastRow(podcast: podcast, isSaved: library.contains(podcast)) {
                            selectedPodcast = podcast
                        } save: {
                            library.toggle(podcast)
                        }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("FOLGEN MIT PERSONEN-TREFFERN")
                    .font(.system(size: 10, weight: .bold)).tracking(1.8).foregroundStyle(.secondary)
                if let errorMessage {
                    ContentUnavailableView("Personensuche nicht verfügbar", systemImage: "person.text.rectangle", description: Text(errorMessage))
                        .frame(maxWidth: .infinity)
                } else if personResults.isEmpty && !isSearching {
                    ContentUnavailableView("Keine Personen-Treffer", systemImage: "person.text.rectangle", description: Text("Versuche einen anderen Suchbegriff."))
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(personResults) { episode in
                        PersonSearchEpisodeRow(episode: episode)
                    }
                }
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 7) {
                        CASTRWordmark()
                        Text("Podcast für alle:").font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if showPriceTicker {
                        CryptoPriceTickerView()
                    }
                }
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(searchMode == .people ? "Person oder Name" : "Podcast oder RSS-Link", text: $query)
                        .focused($searchIsFocused)
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    if !query.isEmpty {
                        Button(action: clearSearch) {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 30, height: 30)
                                .background(.thinMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Sucheingabe löschen")
                    }
                }
                .padding(13)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                if !hasActiveQuery && playback.isConnectionInterrupted {
                    ConnectionInterruptedBanner()
                }

                if hasActiveQuery {
                    Picker("Suchbereich", selection: $searchMode) {
                        ForEach(PodcastSearchMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Suchbereich auswählen")

                    if isSearching {
                        ProgressView("Suche läuft…")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    activeSearchResults
                } else {
                    if showContinueListening,
                       playback.shouldShowResumePlayer, let episode = playback.currentEpisode {
                        ContinueListeningCard(
                            episode: episode,
                            progress: playback.progress,
                            duration: playback.effectiveDuration,
                            isPlaying: playback.isPlaying,
                            returningAfterBreak: playback.isReturningAfterBreak,
                            action: {
                                if playback.isPlaying { playback.togglePlayback() }
                                else { playback.play(episode) }
                            },
                            onDismiss: {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
                                    playback.dismissResumePlayer()
                                }
                            }
                        )
                    }

                    if showRecentlyPlayed, !recentEpisodeCards.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("ZULETZT GEHÖRT")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.8)
                                .foregroundStyle(.secondary)
                            ForEach(recentEpisodeCards) { episode in
                                PodcastEpisodeRow(episode: episode)
                            }
                        }
                        .padding(14)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                    }

                    if searchMode == .podcasts && showPodcastSuggestions {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .center) {
                                Text("Finde neue Stimmen").font(.system(size: 20, weight: .semibold, design: .rounded))
                                Spacer(minLength: 8)
                                if canShuffleHomeRecommendations {
                                    Button {
                                        Task { await shuffleHomeRecommendations() }
                                    } label: {
                                        Image(systemName: "shuffle")
                                            .font(.system(size: 13, weight: .semibold))
                                            .frame(width: 30, height: 30)
                                            .background(.thinMaterial, in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Drei neue Podcast-Vorschläge laden")
                                    .disabled(isLoadingHomeRecommendations)
                                }
                            }
                            Text("Suche in öffentlichen Podcasts, öffne die Folgenliste und streame direkt aus dem RSS-Feed.")
                                .font(.system(size: 13)).foregroundStyle(.secondary)
                            Text("DIREKT ZUM HÖREN").font(.system(size: 10, weight: .bold)).tracking(1.8).foregroundStyle(.secondary)
                            ForEach(visibleHomeRecommendations) { podcast in
                                PodcastRow(podcast: podcast, isSaved: false) {
                                    selectedPodcast = podcast
                                } save: {
                                    library.toggle(podcast)
                                }
                            }
                            if isLoadingHomeRecommendations && visibleHomeRecommendations.count < 3 {
                                ProgressView("Weitere Podcasts werden geladen…")
                                    .font(.caption)
                            }
                            HStack(spacing: 8) {
                                topic("Bitcoin", query: "Bitcoin podcast")
                                topic("Technik", query: "Technologie Podcast")
                                topic("Wissen", query: "Wissenschaft Podcast")
                            }
                        }
                        .padding(17)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            }
            .padding(18)
            .padding(.bottom, playback.shouldShowResumePlayer ? 72 : 0)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedPodcast) { podcast in
            PodcastDetailView(podcast: podcast)
        }
        .onChange(of: query) { _, value in
            searchGeneration += 1
            isSearching = false
            errorMessage = nil
            popularityError = nil
            let term = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if term.isEmpty {
                results = []
                personResults = []
                lastPodcastSearchTerm = ""
                lastPersonSearchTerm = ""
                searchSort = .catalog
                trendingPodcastIDs = []
            } else if searchMode == .podcasts {
                results = []
                lastPodcastSearchTerm = ""
            } else {
                personResults = []
                lastPersonSearchTerm = ""
            }
        }
        .onChange(of: searchMode) { _, _ in
            searchGeneration += 1
            isSearching = false
            errorMessage = nil
            popularityError = nil
        }
        .task(id: searchTaskID) {
            await searchAfterInputChange()
        }
        .task(id: recommendationRequestKey) {
            await loadHomeRecommendationsIfNeeded()
        }
        .task {
            guard !priceTickerChoiceMade && !showPriceTicker else { return }
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            guard !Task.isCancelled, !priceTickerChoiceMade, !showPriceTicker else { return }
            showPricePromptPreview = true
        }
        .alert("Bitcoin-Euro-Kurs anzeigen?", isPresented: $showPricePromptPreview) {
            Button("Jetzt nicht", role: .cancel) {
                priceTickerChoiceMade = true
                showPriceTicker = false
            }
            Button("Aktivieren") {
                priceTickerAsset = CryptoAsset.bitcoin.rawValue
                priceTickerCurrency = CryptoFiat.eur.rawValue
                useCustomPriceAPI = false
                showPriceTicker = true
                priceTickerChoiceMade = true
            }
        } message: {
            Text("mempool.space ist die Kursquelle für den Bitcoin-Euro-Kurs. Du kannst die Anzeige jederzeit in den Einstellungen ändern.")
        }
    }

    private func clearSearch() {
        searchGeneration += 1
        query = ""
        results = []
        personResults = []
        lastPodcastSearchTerm = ""
        lastPersonSearchTerm = ""
        errorMessage = nil
        popularityError = nil
        trendingPodcastIDs = []
        searchSort = .catalog
        searchMode = .podcasts
        isSearching = false
        searchIsFocused = false
    }

    @MainActor
    private func sortByPopularity() async {
        guard catalog.podcastIndexConfigured else {
            popularityError = "Beliebtheit ist verfügbar, sobald die Podcast-Index-Verbindung eingerichtet ist."
            return
        }
        popularityError = nil
        do {
            trendingPodcastIDs = try await catalog.trendingPodcastIDs() ?? []
            searchSort = .popularity
        } catch {
            popularityError = "Die Beliebtheit konnte gerade nicht geladen werden."
        }
    }

    private func topic(_ title: String, query searchTerm: String) -> some View {
        Button(title) { query = searchTerm }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 11).padding(.vertical, 7)
            .background(Color(uiColor: .tertiarySystemBackground), in: Capsule())
            .accessibilityHint("Sucht öffentliche Podcasts zu \(title) im Podcast-Katalog.")
    }

    @MainActor
    private func searchAfterInputChange() async {
        let term = trimmedQuery
        searchGeneration += 1
        let taskGeneration = searchGeneration

        guard !term.isEmpty else {
            isSearching = false
            return
        }

        let cachedTerm = searchMode == .podcasts ? lastPodcastSearchTerm : lastPersonSearchTerm
        if cachedTerm == term {
            isSearching = false
            errorMessage = nil
            return
        }

        if searchMode == .podcasts {
            results = []
            lastPodcastSearchTerm = ""
        } else {
            personResults = []
            lastPersonSearchTerm = ""
        }
        isSearching = true
        errorMessage = nil

        do {
            try await Task.sleep(for: .milliseconds(350))
        } catch {
            return
        }
        guard !Task.isCancelled, taskGeneration == searchGeneration else { return }
        await search()
    }

    @MainActor
    private func loadHomeRecommendationsIfNeeded() async {
        let fixedRecommendations = catalog.featuredPodcasts.filter { !library.contains($0) }
        let needed = max(0, 3 - fixedRecommendations.count)
        guard needed > 0, visibleHomeRecommendations.count < 3 else { return }

        isLoadingHomeRecommendations = true
        defer { isLoadingHomeRecommendations = false }
        do {
            let recommendations = try await catalog.recommendedPodcasts()
            guard !Task.isCancelled else { return }
            homeRecommendations = recommendations.filter { !catalog.featuredPodcasts.contains($0) }
        } catch {
            guard !Task.isCancelled else { return }
            homeRecommendations = []
        }
    }

    @MainActor
    private func shuffleHomeRecommendations() async {
        guard canShuffleHomeRecommendations else { return }
        isLoadingHomeRecommendations = true
        defer { isLoadingHomeRecommendations = false }
        do {
            let recommendations = try await catalog.recommendedPodcasts()
            guard !Task.isCancelled else { return }
            homeRecommendations = recommendations.filter { !catalog.featuredPodcasts.contains($0) }
            let currentKeys = Set(visibleHomeRecommendations.map(recommendationKey))
            let fresh = homeRecommendations.filter {
                !library.contains($0) && !currentKeys.contains(recommendationKey($0))
            }
            shuffledHomeRecommendations = Array(fresh.shuffled().prefix(3))
        } catch {
            shuffledHomeRecommendations = []
            errorMessage = "Neue Podcast-Vorschläge konnten gerade nicht geladen werden."
        }
    }

    @MainActor
    private func search() async {
        let term = trimmedQuery
        guard !term.isEmpty else { return }
        searchGeneration += 1
        let requestGeneration = searchGeneration
        isSearching = true
        errorMessage = nil
        popularityError = nil
        trendingPodcastIDs = []
        searchSort = .catalog

        if searchMode == .people {
            personResults = []
            lastPersonSearchTerm = ""
        } else {
            results = []
            lastPodcastSearchTerm = ""
        }

        do {
            if searchMode == .people {
                let found = try await catalog.searchEpisodesByPerson(term)
                guard requestGeneration == searchGeneration else { return }
                personResults = found
                if found.isEmpty {
                    errorMessage = "Versuche einen anderen Namen oder Suchbegriff."
                } else {
                    lastPersonSearchTerm = term
                }
            } else {
                let found: [Podcast]
                if let feedURL = URL(string: term),
                   ["http", "https"].contains(feedURL.scheme?.lowercased() ?? ""),
                   feedURL.host != nil {
                    found = [try await catalog.podcast(fromFeedURL: feedURL)]
                } else {
                    found = try await catalog.search(term)
                }
                guard requestGeneration == searchGeneration else { return }
                results = found
                if found.isEmpty && rssSuggestions.isEmpty {
                    errorMessage = "Versuche einen anderen Suchbegriff."
                } else {
                    lastPodcastSearchTerm = term
                }
            }
        } catch {
            guard requestGeneration == searchGeneration else { return }
            errorMessage = error.localizedDescription
        }

        if requestGeneration == searchGeneration { isSearching = false }
    }

}

private struct ContinueListeningCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGFloat = 0
    @State private var dragStartOffset: CGFloat = 0
    @State private var isTrackingHorizontalDrag = false

    let episode: PodcastEpisode
    let progress: Double
    let duration: Double
    let isPlaying: Bool
    let returningAfterBreak: Bool
    let action: () -> Void
    let onDismiss: () -> Void

    private let actionWidth: CGFloat = 88

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(action: onDismiss) {
                VStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Ausblenden")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(width: actionWidth, height: 78)
                .background(.red, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Weiterhören-Karte ausblenden")
            .opacity(dragOffset < -12 ? 1 : 0)
            .accessibilityHidden(dragOffset >= -12)
            .allowsHitTesting(dragOffset < -12)

            BorderBeam(colorVariant: .mono, active: isPlaying, borderRadius: 16) {
                cardContents
            }
                .offset(x: dragOffset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height) * 1.25 else { return }
                            if !isTrackingHorizontalDrag {
                                isTrackingHorizontalDrag = true
                                dragStartOffset = dragOffset
                            }
                            dragOffset = min(0, max(-actionWidth, dragStartOffset + value.translation.width))
                        }
                        .onEnded { value in
                            guard isTrackingHorizontalDrag else { return }
                            isTrackingHorizontalDrag = false
                            let target: CGFloat = value.translation.width < -42 || dragOffset < -actionWidth / 2
                                ? -actionWidth
                                : 0
                            withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.32, dampingFraction: 0.88)) {
                                dragOffset = target
                            }
                        }
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAction(named: Text("Weiterhören ausblenden"), onDismiss)
    }

    private var cardContents: some View {
        HStack(spacing: 12) {
            ArtworkView(url: episode.artworkURL, size: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text(isPlaying ? "LÄUFT GERADE" : (returningAfterBreak ? "WIEDER REINHÖREN" : "WEITERHÖREN"))
                    .font(.system(size: 9, weight: .bold))
                    .tracking(isPlaying ? 1.1 : 1.4)
                    .foregroundStyle(isPlaying ? Color.purple : (returningAfterBreak ? CASTRBrandPalette.lavender : Color.secondary))
                Text(episode.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                if duration.isFinite, duration > 0 {
                    Text("\(playerTime(progress)) noch \(playerTime(max(0, duration - progress)))")
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                } else {
                    Text("Laufzeit wird geladen …")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: action) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(.thinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Wiedergabe pausieren" : "Weiterhören")
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func playerTime(_ seconds: Double) -> String {
        let value = max(0, Int(seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

private struct ConnectionInterruptedBanner: View {
    var body: some View {
        HStack(spacing: 9) {
            ThinkingOrb(state: .connecting, size: .px20, displaySize: 19)
                .frame(width: 20, height: 20)
            Text("Verbindung unterbrochen – neuer Versuch läuft.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct LatestEpisodesView: View {
    @EnvironmentObject private var library: PodcastLibraryStore
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @EnvironmentObject private var downloads: PodcastDownloads
    @State private var latestEpisodes: [PodcastEpisode] = []
    @State private var failedFeedCount = 0
    @State private var isLoading = false

    private var subscriptionIDs: [String] { library.podcasts.map(\.id) }

    var body: some View {
        List {
            if isLoading && latestEpisodes.isEmpty {
                ProgressView("Neue Folgen werden geladen…")
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
            }

            if latestEpisodes.isEmpty, !isLoading {
                ContentUnavailableView(
                    failedFeedCount == 0 ? "Noch keine neuen Folgen" : "Folgen gerade nicht verfügbar",
                    systemImage: failedFeedCount == 0 ? "checkmark.circle" : "wifi.exclamationmark",
                    description: Text(failedFeedCount == 0
                        ? "Sobald deine abonnierten Podcasts Folgen veröffentlichen, erscheinen sie hier."
                        : "Einige abonnierte RSS-Feeds konnten nicht geladen werden. Ziehe zum Aktualisieren nach unten.")
                )
                .listRowSeparator(.hidden)
            }

            if !latestEpisodes.isEmpty {
                Section {
                    ForEach(latestEpisodes) { episode in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(episode.podcastTitle ?? "Podcast")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.leading, 2)
                            PodcastEpisodeRow(episode: episode)
                        }
                        .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
                    }
                } header: {
                    Text("Neueste zuerst")
                } footer: {
                    if failedFeedCount > 0 {
                        Text("\(failedFeedCount) abonnierte Feeds konnten nicht aktualisiert werden.")
                    }
                }
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if playback.shouldShowResumePlayer {
                Color.clear.frame(height: 70)
            }
        }
        .navigationTitle("Neue Folgen")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await loadLatestEpisodes() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Neue Folgen aktualisieren")
                .disabled(isLoading)
            }
        }
        .task(id: subscriptionIDs) { await loadLatestEpisodes() }
        .refreshable { await loadLatestEpisodes() }
    }

    @MainActor
    private func loadLatestEpisodes() async {
        let podcasts = library.podcasts
        guard !podcasts.isEmpty else {
            latestEpisodes = []
            failedFeedCount = 0
            return
        }

        isLoading = true
        defer { isLoading = false }
        failedFeedCount = 0
        var collected: [PodcastEpisode] = []
        let maximumConcurrentFeeds = min(4, podcasts.count)

        await withTaskGroup(of: (podcast: Podcast, episodes: [PodcastEpisode]?, failed: Bool).self) { group in
            var nextIndex = 0
            while nextIndex < maximumConcurrentFeeds {
                let podcast = podcasts[nextIndex]
                group.addTask {
                    do { return (podcast, try await PodcastCatalog().episodes(for: podcast), false) }
                    catch { return (podcast, nil, true) }
                }
                nextIndex += 1
            }

            while let result = await group.next() {
                if let episodes = result.episodes {
                    await PodcastEpisodeNotifications.shared.recordFetchedEpisodes(for: result.podcast, episodes: episodes)
                    if let feedURL = result.podcast.feedURL {
                        downloads.reconcileAvailability(for: feedURL, with: episodes)
                    }
                    let newestForShow = episodes.filter { !$0.isTrailer }.sorted {
                        ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast)
                    }
                    collected.append(contentsOf: newestForShow.prefix(5))
                } else if result.failed {
                    failedFeedCount += 1
                }

                if nextIndex < podcasts.count {
                    let podcast = podcasts[nextIndex]
                    group.addTask {
                        do { return (podcast, try await PodcastCatalog().episodes(for: podcast), false) }
                        catch { return (podcast, nil, true) }
                    }
                    nextIndex += 1
                }
            }
        }

        guard !Task.isCancelled else { return }
        var seen = Set<String>()
        latestEpisodes = collected
            .filter { seen.insert("\($0.podcastFeedURL?.absoluteString ?? "")|\($0.id)").inserted }
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
    }
}

private enum LibrarySourceFilter: String, CaseIterable, Identifiable {
    case all = "Alle"
    case podcastIndex = "Podcast Index"
    case rss = "RSS"
    case opml = "OPML"

    var id: Self { self }

    func includes(_ podcast: Podcast) -> Bool {
        let isLegacyOPML = podcast.catalogSource == .customRSS && podcast.author == "OPML-Import"
        return switch self {
        case .all: true
        case .podcastIndex: podcast.catalogSource == .podcastIndex
        case .rss: [.apple, .featured, .customRSS].contains(podcast.catalogSource) && !isLegacyOPML
        case .opml: podcast.catalogSource == .opml || isLegacyOPML
        }
    }
}

private struct LibraryView: View {
    @EnvironmentObject private var library: PodcastLibraryStore
    @EnvironmentObject private var downloads: PodcastDownloads
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @State private var selectedPodcast: Podcast?
    @State private var confirmingDelete = false
    @State private var sortOrder: LibrarySortOrder = .recentlyAdded
    @State private var sourceFilter: LibrarySourceFilter = .all
    @State private var importingOPML = false
    @State private var exportingOPML = false
    @State private var exportDocument = OPMLTransferDocument(data: Data())
    @State private var importError: String?
    @State private var settingsPresented = false

    private var sortedPodcasts: [Podcast] {
        let sorted: [Podcast]
        switch sortOrder {
        case .recentlyAdded: sorted = library.podcasts
        case .name: sorted = library.podcasts.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
        return sorted.filter { sourceFilter.includes($0) }
    }

    var body: some View {
        Group {
            if library.podcasts.isEmpty && downloads.episodes.isEmpty {
                ContentUnavailableView("Noch leer", systemImage: "books.vertical", description: Text("Gespeicherte Podcasts erscheinen hier."))
            } else {
                List {
                    if !downloads.episodes.isEmpty {
                        Section {
                            ForEach(downloads.episodes) { saved in
                                HStack(spacing: 12) {
                                    Button { playback.play(downloads.playable(saved)) } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(saved.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
                                            if let show = saved.podcastTitle {
                                                Text(show).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                            }
                                            Text(ByteCountFormatter.string(fromByteCount: saved.bytes, countStyle: .file))
                                                .font(.caption).foregroundStyle(.secondary)
                                            if saved.isUnavailableFromOfficialFeed {
                                                Text("Nicht mehr im offiziellen Feed. Deine Offline-Kopie kannst du weiter anhören.")
                                                    .font(.caption2)
                                                    .foregroundStyle(.orange)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            } else if downloads.availabilityCheckErrorIDs.contains(saved.id) {
                                                Text("Feed konnte gerade nicht geprüft werden.")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                    if downloads.checkingAvailabilityIDs.contains(saved.id) {
                                        ProgressView().frame(width: 30, height: 34)
                                    } else {
                                        Button {
                                            Task { await downloads.checkAvailability(saved) }
                                        } label: {
                                            Image(systemName: "arrow.clockwise.circle")
                                                .font(.system(size: 19))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 30, height: 34)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Feed-Verfügbarkeit prüfen")
                                    }
                                    Button { downloads.remove(saved) } label: {
                                        Image(systemName: "trash").foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Offline-Folge löschen")
                                }
                                .padding(.vertical, 4)
                            }
                        } header: {
                            HStack {
                                Text("OFFLINE · \(downloads.episodes.count) · \(downloads.totalSize)")
                                Spacer()
                                Button("Alle löschen") { confirmingDelete = true }
                                    .font(.caption)
                                    .textCase(nil)
                            }
                        }
                    }
                    if !library.podcasts.isEmpty {
                        Section("Podcasts · \(sortedPodcasts.count)") {
                            if sortedPodcasts.isEmpty {
                                ContentUnavailableView("Keine Podcasts aus dieser Quelle", systemImage: "line.3.horizontal.decrease.circle", description: Text("Ändere den Quellenfilter, um weitere Podcasts anzuzeigen."))
                                    .listRowSeparator(.hidden)
                            } else {
                                ForEach(sortedPodcasts) { podcast in
                                    PodcastRow(podcast: podcast, isSaved: true, showsEpisodeCount: true, showsLibraryToggle: false) {
                                        selectedPodcast = podcast
                                    } save: {
                                        library.remove(podcast)
                                    }
                                    .listRowBackground(Color.clear)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            withAnimation(.snappy(duration: 0.24)) {
                                                library.remove(podcast)
                                            }
                                        } label: {
                                            Label("Podcast löschen", systemImage: "trash")
                                        }
                                    }
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            withAnimation(.snappy(duration: 0.24)) {
                                                library.remove(podcast)
                                            }
                                        } label: {
                                            Label("Podcast löschen", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if playback.shouldShowResumePlayer {
                        Color.clear.frame(height: 70)
                    }
                }
                .confirmationDialog("Alle Offline-Folgen löschen?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Alle Folgen löschen", role: .destructive) { downloads.removeAll() }
                } message: {
                    Text("Dadurch werden \(downloads.totalSize) Speicherplatz freigegeben.")
                }
            }
        }
        .navigationTitle("Mediathek")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { settingsPresented = true } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 16, weight: .regular))
                }
                .accessibilityLabel("Einstellungen")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("OPML importieren", systemImage: "square.and.arrow.down") {
                        importingOPML = true
                    }
                    Button("OPML exportieren", systemImage: "square.and.arrow.up") {
                        exportDocument = OPMLTransferDocument(data: PodcastOPML.export(library.podcasts))
                        exportingOPML = true
                    }
                    Section("Quelle") {
                        Picker("Podcast-Quelle", selection: $sourceFilter) {
                            ForEach(LibrarySourceFilter.allCases) { filter in
                                Text(filter.rawValue).tag(filter)
                            }
                        }
                    }
                    Section("Sortierung") {
                        Picker("Sortieren", selection: $sortOrder) {
                            Text("Zuletzt hinzugefügt").tag(LibrarySortOrder.recentlyAdded)
                            Text("Name A–Z").tag(LibrarySortOrder.name)
                        }
                    }
                } label: {
                    Label("Filter & Sortierung", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
        }
        .sheet(isPresented: $settingsPresented) { SettingsView() }
        .fileImporter(isPresented: $importingOPML, allowedContentTypes: [.xml, .plainText], allowsMultipleSelection: false) { result in
            Task { await importOPML(result) }
        }
        .fileExporter(isPresented: $exportingOPML, document: exportDocument, contentType: .xml, defaultFilename: "CASTR-Mediathek") { _ in }
        .alert("OPML-Import fehlgeschlagen", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "Die OPML-Datei konnte nicht gelesen werden.")
        }
        .navigationDestination(item: $selectedPodcast) { podcast in
            PodcastDetailView(podcast: podcast)
        }
    }

    @MainActor
    private func importOPML(_ result: Result<[URL], Error>) async {
        do {
            guard let url = try result.get().first else { return }
            let didStartAccess = url.startAccessingSecurityScopedResource()
            defer { if didStartAccess { url.stopAccessingSecurityScopedResource() } }
            let imported = PodcastOPML.parse(try Data(contentsOf: url))
            guard !imported.isEmpty else {
                importError = "In der Datei wurden keine gültigen RSS-Feed-Adressen gefunden."
                return
            }
            for podcast in imported where !library.contains(podcast) {
                library.toggle(podcast)
            }
        } catch {
            importError = error.localizedDescription
        }
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var library: PodcastLibraryStore
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @EnvironmentObject private var downloads: PodcastDownloads
    @Environment(\.dismiss) private var dismiss
    @State private var defaultRate = 1.0
    @State private var skipInterval = 15
    @State private var confirmingDelete = false
    @State private var confirmingFullReset = false
    @AppStorage("castr.home.showContinueListening") private var showContinueListening = true
    @AppStorage("castr.home.showRecentlyPlayed") private var showRecentlyPlayed = true
    @AppStorage("castr.home.showPodcastSuggestions") private var showPodcastSuggestions = true
    @AppStorage(PodcastEpisodeNotifications.enabledPreferenceKey) private var newEpisodeNotificationsEnabled = false
    @State private var isRequestingNotificationPermission = false

    private let rates: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3]

    var body: some View {
        NavigationStack {
            Form {
                Section("Wiedergabe") {
                    Picker("Standardtempo", selection: $defaultRate) {
                        ForEach(rates, id: \.self) { rate in
                            Text("\(rate.formatted(.number.precision(.fractionLength(0...2))))×").tag(rate)
                        }
                    }
                    .onChange(of: defaultRate) { _, value in playback.setDefaultPlaybackSpeed(value) }
                    Picker("Sprungintervall", selection: $skipInterval) {
                        ForEach(PodcastPlaybackStore.skipIntervalOptions, id: \.self) { interval in
                            Text("\(interval) Sekunden").tag(interval)
                        }
                    }
                    .onChange(of: skipInterval) { _, value in playback.setSkipInterval(value) }
                    LabeledContent("Offline gespeichert", value: "\(downloads.episodes.count) Folgen · \(downloads.totalSize)")
                    if !downloads.episodes.isEmpty {
                        Button("Offline-Folgen löschen", role: .destructive) { confirmingDelete = true }
                    }
                }

                Section("Startseite") {
                    Toggle("Weiterhören anzeigen", isOn: $showContinueListening)
                    Toggle("Zuletzt gehört anzeigen", isOn: $showRecentlyPlayed)
                    Toggle("Podcast‑Vorschläge anzeigen", isOn: $showPodcastSuggestions)
                    if !playback.recentEpisodes.isEmpty {
                        Button("Hörverlauf löschen", role: .destructive) {
                            playback.clearRecentEpisodes()
                        }
                    }
                }

                Section("Mitteilungen") {
                    Toggle("Neue Folgen melden", isOn: Binding(
                        get: { newEpisodeNotificationsEnabled },
                        set: { wantsNotifications in
                            guard !isRequestingNotificationPermission else { return }
                            if wantsNotifications {
                                isRequestingNotificationPermission = true
                                Task {
                                    let granted = await PodcastEpisodeNotifications.shared.enable()
                                    newEpisodeNotificationsEnabled = granted
                                    isRequestingNotificationPermission = false
                                }
                            } else {
                                newEpisodeNotificationsEnabled = false
                                PodcastEpisodeNotifications.shared.disable()
                            }
                        }
                    ))
                    .disabled(isRequestingNotificationPermission)

                    Text("CASTR prüft abonnierte RSS-Feeds direkt auf diesem Gerät. iOS entscheidet, wann Hintergrundaktualisierungen laufen; Mitteilungen können verspätet kommen. Feed-Anbieter sehen bei Abrufen deine IP-Adresse.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                CryptoPriceSettingsSection()

                Section("Datenschutz") {
                    Label("Kein Konto und kein Werbe-Tracking", systemImage: "hand.raised")
                    Text("CASTR speichert Bibliothek, Warteschlange und Wiedergabeposition lokal auf diesem Gerät. Katalog, RSS-Feeds, Cover und Audio werden direkt von ihren Anbietern geladen; dabei sehen diese deine IP-Adresse. CASTR sendet keine Konto- oder Hörverlaufsdaten mit.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("CASTR verwendet die normale iOS-Netzwerkverbindung und blockiert keine systemweiten VPN-Verbindungen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Alle App-Daten löschen", role: .destructive) {
                        confirmingFullReset = true
                    }
                }

                Section("Über CASTR") {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }

                Section {
                    VStack(spacing: 4) {
                        Text("CASTR by J.D.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("\u{E000}")
                            .font(.custom("CASTRSignal-Regular", fixedSize: 30))
                            .foregroundStyle(Color.secondary.opacity(0.6))
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowSeparator(.hidden)
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }
                }
            }
            .confirmationDialog("Offline-Folgen löschen?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Alle Folgen löschen", role: .destructive) { downloads.removeAll() }
            } message: {
                Text("Dadurch werden \(downloads.totalSize) Speicherplatz freigegeben.")
            }
            .confirmationDialog("Alle App-Daten löschen?", isPresented: $confirmingFullReset, titleVisibility: .visible) {
                Button("Alles löschen und zurücksetzen", role: .destructive) {
                    performFullReset()
                }
                Button("Abbrechen", role: .cancel) { }
            } message: {
                Text("Podcasts, Offline-Folgen, Wiedergabepositionen, Verlauf, Einstellungen und gespeicherte API-Schlüssel werden von diesem Gerät entfernt.")
            }
            .onAppear {
                defaultRate = playback.defaultSpeed
                skipInterval = playback.skipInterval
            }
        }
    }

    @MainActor
    private func performFullReset() {
        PodcastEpisodeNotifications.shared.clearForFullReset()
        playback.resetAllData()
        downloads.removeAll()
        library.removeAll()
        LegacyCredentialPurge.clearAll()
        URLCache.shared.removeAllCachedResponses()

        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("castr.") {
            defaults.removeObject(forKey: key)
        }
        defaults.set(true, forKey: "castr.priceTicker.enabled")
        NotificationCenter.default.post(name: .castrDidResetLocalData, object: nil)
        Task { await PrivacyNetwork.clearArtworkCache() }
    }
}

private struct OPMLTransferDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.xml, .plainText] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private enum LibrarySortOrder: Hashable {
    case recentlyAdded
    case name
}

private enum EpisodeSortOrder: String, CaseIterable, Identifiable {
    case newest = "Neueste"
    case unplayed = "Ungespielt"
    var id: String { rawValue }
}

private struct PodcastDetailView: View {
    let podcast: Podcast
    @EnvironmentObject private var library: PodcastLibraryStore
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @EnvironmentObject private var downloads: PodcastDownloads
    @State private var episodes: [PodcastEpisode] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var episodeSortOrder: EpisodeSortOrder = .newest
    @State private var showingPodcastInfo = false
    @State private var confirmingLibraryRemoval = false
    @State private var showPlaybackSettings = false
    private let catalog = PodcastCatalog()

    private var visibleEpisodes: [PodcastEpisode] {
        switch episodeSortOrder {
        case .newest:
            episodes.sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        case .unplayed:
            episodes.filter { !playback.hasPlayed($0) }
                .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    ArtworkView(url: podcast.artworkURL, size: 84)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 4) {
                        Button { showingPodcastInfo = true } label: {
                            HStack(alignment: .top, spacing: 8) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(podcast.title).font(.headline).multilineTextAlignment(.leading)
                                    Text(podcast.author).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                                }
                                Image(systemName: "info.circle")
                                    .font(.system(size: 15, weight: .regular))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Informationen zu \(podcast.title)")
                            if library.contains(podcast) {
                                Button { confirmingLibraryRemoval = true } label: {
                                    Image(systemName: "minus.circle")
                                        .font(.system(size: 18, weight: .regular))
                                        .foregroundStyle(.red)
                                        .frame(width: 40, height: 40)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Podcast aus der Mediathek entfernen")
                            }
                        }
                        if library.contains(podcast) {
                            Label("In der Mediathek", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        } else {
                            Button {
                                withAnimation(.snappy(duration: 0.24)) {
                                    library.add(podcast)
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Text("Zur Mediathek hinzufügen")
                                    Image(systemName: "plus")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 25, height: 25)
                                        .background(CASTRBrandPalette.lavender, in: Circle())
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.plain)
                        }
                    }

                }
                .padding(.vertical, 5)
            }
            Section {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showPlaybackSettings.toggle()
                    }
                } label: {
                    HStack {
                        Text("Wiedergabe für diese Sendung")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showPlaybackSettings ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showPlaybackSettings ? "Ausgeklappt" : "Eingeklappt")
                .accessibilityHint("Tippen, um die sendungsspezifische Wiedergabe aufzuklappen")

                if showPlaybackSettings {
                    Picker("Intro überspringen", selection: Binding(
                        get: { playback.introSkipSeconds(for: podcast) },
                        set: { playback.setIntroSkipSeconds($0, for: podcast) }
                    )) {
                        ForEach(PodcastPlaybackStore.showSkipOptions, id: \.self) { seconds in
                            Text(seconds == 0 ? "Nie" : "\(seconds) Sekunden").tag(seconds)
                        }
                    }
                    Picker("Outro überspringen", selection: Binding(
                        get: { playback.outroSkipSeconds(for: podcast) },
                        set: { playback.setOutroSkipSeconds($0, for: podcast) }
                    )) {
                        ForEach(PodcastPlaybackStore.showSkipOptions, id: \.self) { seconds in
                            Text(seconds == 0 ? "Nie" : "\(seconds) Sekunden").tag(seconds)
                        }
                    }
                }
            }
            if !library.contains(podcast), let trailer = episodes.filter(\.isTrailer).max(by: {
                ($0.publishedAt ?? .distantPast) < ($1.publishedAt ?? .distantPast)
            }) {
                Section("Sendungstrailer") {
                    PodcastEpisodeRow(episode: trailer)
                }
            }
            Section {
                if isLoading { ProgressView().frame(maxWidth: .infinity) }
                if let errorMessage {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(errorMessage).font(.subheadline).foregroundStyle(.secondary)
                        Button("Erneut laden") { Task { await loadEpisodes() } }
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.vertical, 6)
                }
                if !isLoading, visibleEpisodes.isEmpty, episodeSortOrder == .unplayed {
                    ContentUnavailableView("Alles angehört", systemImage: "checkmark.circle", description: Text("Für diese Sendung gibt es keine ungespielten Folgen."))
                }
                ForEach(visibleEpisodes.filter { !$0.isTrailer }) { episode in
                    PodcastEpisodeRow(episode: episode)
                }
            } header: {
                Text(episodeSortOrder == .newest ? "Neueste Folgen" : "Ungespielte Folgen")
            }
        }
        .navigationTitle(podcast.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Folgen", selection: $episodeSortOrder) {
                        ForEach(EpisodeSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
                .accessibilityLabel("Folgen sortieren")
            }
            if let feedURL = podcast.feedURL {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: feedURL, subject: Text(podcast.title)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Podcast teilen")
                }
            }
        }
        .sheet(isPresented: $showingPodcastInfo) {
            PodcastInformationSheet(podcast: podcast)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .confirmationDialog("Podcast aus der Mediathek entfernen?", isPresented: $confirmingLibraryRemoval, titleVisibility: .visible) {
            Button("Podcast löschen", role: .destructive) {
                withAnimation(.snappy(duration: 0.24)) {
                    library.remove(podcast)
                }
            }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Der Podcast wird aus deiner Mediathek entfernt. Deine gespeicherten Wiedergabepositionen bleiben erhalten.")
        }
        .task { await loadEpisodes() }
    }

    @MainActor
    private func loadEpisodes() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let loadedEpisodes = try await catalog.episodes(for: podcast)
            episodes = loadedEpisodes
            if let feedURL = podcast.feedURL {
                downloads.reconcileAvailability(for: feedURL, with: loadedEpisodes)
            }
        }
        catch { errorMessage = error.localizedDescription }
    }
}

private struct PodcastInformationSheet: View {
    let podcast: Podcast
    @Environment(\.dismiss) private var dismiss
    @State private var info: PodcastAboutInfo?
    @State private var isLoading = true
    @State private var loadFailed = false
    private let catalog = PodcastCatalog()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 14) {
                        ArtworkView(url: podcast.artworkURL, size: 76)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(podcast.title).font(.title3.weight(.semibold))
                            Text(info?.author ?? podcast.author)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if isLoading {
                        ProgressView("Podcast-Infos werden geladen…")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let description = info?.description?.strippingHTML, !description.isEmpty {
                        Text(description)
                            .font(.body)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if !isLoading && !loadFailed {
                        ContentUnavailableView(
                            "Keine Beschreibung hinterlegt",
                            systemImage: "text.alignleft",
                            description: Text("Dieser Feed enthält keine allgemeine Podcast-Beschreibung.")
                        )
                    }

                    if let people = info?.people, !people.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("MITWIRKENDE")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.6)
                                .foregroundStyle(.secondary)
                            ForEach(people) { person in
                                HStack(spacing: 8) {
                                    Image(systemName: "person.fill")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(person.name).font(.subheadline.weight(.medium))
                                    Text(person.role.capitalized)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if loadFailed {
                        Text("Feed-Informationen konnten gerade nicht geladen werden.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Über den Podcast")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 30, height: 30)
                            .background(.thinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Podcast-Informationen schließen")
                }
            }
        }
        .task { await loadInfo() }
    }

    @MainActor
    private func loadInfo() async {
        do { info = try await catalog.about(for: podcast) }
        catch { loadFailed = true }
        isLoading = false
    }
}

private struct PodcastEpisodeRow: View {
    let episode: PodcastEpisode
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @EnvironmentObject private var downloads: PodcastDownloads

    var body: some View {
        HStack(spacing: 12) {
            Button { playback.play(episode) } label: {
                HStack(spacing: 11) {
                    ArtworkView(url: episode.artworkURL, size: 48)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(episode.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.primary)
                        if let date = episode.publishedAt {
                            Text(date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(episode.summary.strippingHTML)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            if downloads.isDownloading(episode) {
                ProgressView().frame(width: 34, height: 34)
            } else {
                Button(action: toggleDownload) {
                    Image(systemName: downloads.contains(episode) ? "checkmark.circle.fill" : "arrow.down.circle")
                        .font(.system(size: 21)).foregroundStyle(downloads.contains(episode) ? Color.accentColor : Color.secondary)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(downloads.contains(episode) ? "Offline-Folge löschen" : "Folge offline speichern")
            }
        }
        .contextMenu {
            Button { playback.playPreview(episode) } label: {
                Label("30-Sekunden-Hörprobe", systemImage: "headphones")
            }
            Button { playback.enqueueNext(episode) } label: {
                Label("Als Nächstes", systemImage: "text.insert")
            }
            Button { playback.enqueueLast(episode) } label: {
                Label("Am Ende einreihen", systemImage: "text.append")
            }
            Button {
                playback.markPlayed(episode, played: !playback.hasPlayed(episode))
            } label: {
                Label(
                    playback.hasPlayed(episode) ? "Als ungespielt markieren" : "Als gespielt markieren",
                    systemImage: playback.hasPlayed(episode) ? "circle" : "checkmark.circle"
                )
            }
            if let audioURL = episode.audioURL {
                ShareLink(item: audioURL, subject: Text(episode.title)) {
                    Label("Folge teilen", systemImage: "square.and.arrow.up")
                }
            }
        }
        .alert("Folge konnte nicht gespeichert werden", isPresented: Binding(
            get: { downloads.hasDownloadFailed(episode) },
            set: { isPresented in
                if !isPresented { downloads.clearDownloadFailure(episode) }
            }
        )) {
            Button("Erneut versuchen") {
                Task { await downloads.save(episode) }
            }
            Button("Schließen", role: .cancel) { }
        } message: {
            Text("Prüfe die Verbindung und versuche es erneut.")
        }
    }

    private func toggleDownload() {
        if let saved = downloads.episodes.first(where: { $0.id == episode.id }) {
            downloads.remove(saved)
        } else {
            Task { await downloads.save(episode) }
        }
    }
}

private struct PersonSearchEpisodeRow: View {
    let episode: PodcastEpisode
    @EnvironmentObject private var playback: PodcastPlaybackStore

    private var isCurrentEpisodePlaying: Bool {
        playback.isPlaying && playback.currentEpisode?.id == episode.id
    }

    var body: some View {
        Button { playback.play(episode) } label: {
            HStack(spacing: 12) {
                ArtworkView(url: episode.artworkURL, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(episode.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text(episode.podcastTitle ?? "Podcast Index")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(episode.summary.strippingHTML)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isCurrentEpisodePlaying ? "speaker.wave.2.fill" : "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 32, height: 32)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Spielt diese Podcast-Folge ab.")
    }
}

private struct PodcastRow: View {
    let podcast: Podcast
    let isSaved: Bool
    var showsEpisodeCount = false
    var showsLibraryToggle = true
    let onOpen: () -> Void
    let save: () -> Void

    @State private var loadedEpisodeCount: Int?
    @State private var isLoadingEpisodeCount = false

    private var episodeCountLabel: String {
        if let loadedEpisodeCount {
            return loadedEpisodeCount == 1 ? "1 Folge" : "\(loadedEpisodeCount) Folgen"
        }
        if podcast.episodeCount > 0 {
            return podcast.episodeCount == 1 ? "1 Folge" : "\(podcast.episodeCount) Folgen"
        }
        return isLoadingEpisodeCount ? "Folgen werden gezählt …" : "Folgenanzahl nicht verfügbar"
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    ArtworkView(url: podcast.artworkURL, size: 54)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(podcast.title).font(.system(size: 14, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        Text(podcast.author).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                        if showsEpisodeCount {
                            Text(episodeCountLabel)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            if showsLibraryToggle {
                Button(action: save) {
                    Image(systemName: isSaved ? "checkmark.circle.fill" : "plus.circle")
                        .font(.system(size: 21))
                        .foregroundStyle(isSaved ? Color.gray : CASTRBrandPalette.lavender)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSaved ? "Aus Mediathek entfernen" : "Zur Mediathek hinzufügen")
            }
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15))
        .task(id: "\(podcast.id)-\(showsEpisodeCount)") {
            guard showsEpisodeCount, podcast.episodeCount == 0, podcast.feedURL != nil else { return }
            isLoadingEpisodeCount = true
            defer { isLoadingEpisodeCount = false }
            do {
                let episodes = try await PodcastCatalog().episodes(for: podcast)
                guard !Task.isCancelled else { return }
                loadedEpisodeCount = episodes.filter { !$0.isTrailer }.count
            } catch {
                guard !Task.isCancelled else { return }
                loadedEpisodeCount = nil
            }
        }
    }
}

private struct ArtworkView: View {
    let url: URL?
    let size: CGFloat
    @State private var loadedImage: UIImage?
    @State private var failedToLoad = false

    var body: some View {
        Group {
            if let loadedImage {
                Image(uiImage: loadedImage).resizable().interpolation(.high).scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: 12).fill(Color(uiColor: .tertiarySystemBackground))
                    .overlay {
                        if url != nil && !failedToLoad { ProgressView() }
                        else { Image(systemName: "waveform").foregroundStyle(.secondary) }
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .task(id: url) {
            loadedImage = nil
            failedToLoad = false
            guard let url else { return }
            do {
                let data = try await PrivacyNetwork.artworkData(from: url)
                guard let image = UIImage(data: data), !Task.isCancelled else {
                    failedToLoad = true
                    return
                }
                loadedImage = image
            } catch {
                failedToLoad = true
            }
        }
    }
}

private struct FullPlayerView: View {
    let episode: PodcastEpisode
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingEpisodeExtras = false
    @State private var showingConnectionNotice = false
    @State private var connectionNoticeTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer(minLength: 12)
                ArtworkView(url: episode.artworkURL, size: 300)
                    .frame(maxWidth: 300, maxHeight: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .shadow(color: .black.opacity(0.28), radius: 22, y: 12)
                    .padding(.horizontal, 18)
                    .offset(y: 23)

                VStack(spacing: 7) {
                    PlayerMarqueeTitle(title: episode.title)
                    if let show = episode.podcastTitle {
                        Text(show).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity)
                .offset(y: 23)

                VStack(spacing: 5) {
                    Slider(value: Binding(get: { sliderProgress }, set: { playback.seek(to: $0) }), in: 0...sliderMaximum)
                        .tint(.primary)
                    HStack {
                        Text(playerTime(playback.progress))
                        Spacer()
                        if playback.effectiveDuration > 0 {
                            Text("−\(playerTime(max(0, playback.effectiveDuration - playback.progress)))")
                        }
                    }
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
                .offset(y: 23)

                HStack {
                    Menu {
                        Menu("Für diese Sendung") {
                            ForEach(Self.speedOptions, id: \.self) { rate in
                                Button("\(Self.speedLabel(rate))×") { playback.setPlaybackSpeed(rate) }
                            }
                        }
                        Menu("Standard für alle Sendungen") {
                            ForEach(Self.speedOptions, id: \.self) { rate in
                                Button("\(Self.speedLabel(rate))×") { playback.setDefaultPlaybackSpeed(rate) }
                            }
                        }
                        Button("Standardtempo für diese Sendung verwenden") {
                            playback.useDefaultSpeedForCurrentShow()
                        }
                    } label: {
                        Label("\(Self.speedLabel(playback.playbackSpeed))×", systemImage: "speedometer")
                    }

                    Spacer()

                    Menu {
                        ForEach([15, 30, 45, 60], id: \.self) { minutes in
                            Button("\(minutes) Minuten") { playback.startSleepTimer(minutes: minutes) }
                        }
                        if playback.canSleepAtChapterEnd {
                            Button("Am Ende dieses Kapitels") { playback.startSleepTimerAtChapterEnd() }
                        }
                        Button("Am Ende dieser Folge") { playback.stopAfterEpisode() }
                        if playback.sleepTimerActive || playback.stopAfterCurrentEpisode {
                            Button("Timer aufheben", role: .destructive) { playback.cancelSleepTimer() }
                        }
                    } label: {
                        Label("Timer", systemImage: playback.sleepTimerActive || playback.stopAfterCurrentEpisode ? "moon.zzz.fill" : "moon.zzz")
                    }

                    Spacer()

                    Menu {
                        if playback.queue.isEmpty {
                            Text("Warteschlange ist leer")
                        } else {
                            ForEach(playback.queue) { queued in
                                Button(queued.title) { playback.playQueued(queued) }
                            }
                            Button("Warteschlange leeren", role: .destructive) { playback.clearQueue() }
                        }
                    } label: {
                        Label("\(playback.queue.count)", systemImage: "text.line.first.and.arrowtriangle.forward")
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .offset(y: 23)

                HStack(spacing: 42) {
                    Button { playback.skip(by: -Double(playback.skipInterval)) } label: {
                        ZStack {
                            Image(systemName: "gobackward").font(.system(size: 30, weight: .regular))
                            Text("\(playback.skipInterval)").font(.system(size: 8, weight: .bold)).offset(y: 2)
                        }
                    }
                    .accessibilityLabel("\(playback.skipInterval) Sekunden zurück")
                    Button { playback.togglePlayback() } label: {
                        PlayerPlayPauseControl(
                            isPlaying: playback.isPlaying,
                            isBuffering: playback.isBuffering,
                            showsConnectingOrb: playback.shouldShowConnectingOrb,
                            reduceMotion: reduceMotion
                        )
                    }
                    .accessibilityLabel(fullPlayerPlaybackLabel)
                    Button { playback.skip(by: Double(playback.skipInterval)) } label: {
                        ZStack {
                            Image(systemName: "goforward").font(.system(size: 30, weight: .regular))
                            Text("\(playback.skipInterval)").font(.system(size: 8, weight: .bold)).offset(y: 2)
                        }
                    }
                    .accessibilityLabel("\(playback.skipInterval) Sekunden vor")
                }
                .buttonStyle(.plain)
                .offset(y: 23)
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    Button {
                        showingEpisodeExtras = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "text.page")
                                .font(.system(size: 14, weight: .medium))
                            Text("Shownotes, Kapitel & Transkripte")
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(
                            Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .layoutPriority(1)
                    .accessibilityLabel("Shownotes, Kapitel und Transkripte")

                    Spacer(minLength: 8)

                    AudioRoutePicker()
                        .frame(width: 40, height: 40)
                        .padding(.trailing, 4)
                }
                .padding(.bottom, 70)
            }
            .padding(26)
            .navigationTitle("Aktuelle Wiedergabe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 30, height: 30)
                            .background(.thinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Player schließen")
                }
            }
            .sheet(isPresented: $showingEpisodeExtras) {
                PodcastEpisodeExtrasView(episode: episode)
            }
        }
        .overlay(alignment: .top) {
            if showingConnectionNotice {
                ConnectionInterruptedBanner()
                    .padding(.horizontal, 18)
                    .padding(.top, 62)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .onChange(of: playback.connectionNoticeVersion) { _, version in
            guard version > 0 else { return }
            showConnectionNotice()
        }
        .onAppear { if playback.isConnectionInterrupted { showConnectionNotice() } }
        .onDisappear { connectionNoticeTask?.cancel() }
    }

    private func showConnectionNotice() {
        connectionNoticeTask?.cancel()
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.2)) {
            showingConnectionNotice = true
        }
        connectionNoticeTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.2)) {
                showingConnectionNotice = false
            }
        }
    }

    private var fullPlayerPlaybackLabel: String {
        if playback.playbackHasFailed { return "Verbindung erneut herstellen" }
        return playback.isPlaying ? "Wiedergabe pausieren" : "Wiedergabe fortsetzen"
    }

    private func playerTime(_ seconds: Double) -> String {
        let value = max(0, Int(seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    private var sliderMaximum: Double {
        playback.effectiveDuration.isFinite && playback.effectiveDuration > 0 ? playback.effectiveDuration : 1
    }

    private var sliderProgress: Double {
        guard playback.progress.isFinite else { return 0 }
        return min(max(playback.progress, 0), sliderMaximum)
    }

    private static let speedOptions = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]

    private static func speedLabel(_ rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...2)))
    }
}

private struct PlayerMarqueeTitle: View {
    let title: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var titleWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    private let gap: CGFloat = 40
    private let scrollDuration: Double = 7
    private let restDuration: Double = 2

    var body: some View {
        GeometryReader { geometry in
            let overflows = titleWidth > geometry.size.width + 1

            ZStack(alignment: .leading) {
                if reduceMotion || !overflows {
                    Text(title)
                        .font(.title3.weight(.bold))
                        .multilineTextAlignment(.center)
                        .lineLimit(reduceMotion ? 2 : 1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(spacing: gap) {
                        titleText
                        titleText.accessibilityHidden(true)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .offset(x: offset)
                    .frame(width: geometry.size.width, height: 32, alignment: .leading)
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.04),
                                .init(color: .black, location: 0.96),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .clipped()
            .background {
                titleText
                    .fixedSize(horizontal: true, vertical: false)
                    .background {
                        GeometryReader { titleGeometry in
                            Color.clear.preference(key: PlayerTitleWidthKey.self, value: titleGeometry.size.width)
                        }
                    }
                    .hidden()
            }
            .onPreferenceChange(PlayerTitleWidthKey.self) { titleWidth = $0 }
            .task(id: "\(title)-\(Int(geometry.size.width))-\(Int(titleWidth))-\(reduceMotion)") {
                offset = 0
                guard !reduceMotion, overflows else { return }

                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }

                    withAnimation(.linear(duration: scrollDuration)) {
                        offset = -(titleWidth + gap)
                    }
                    try? await Task.sleep(for: .seconds(scrollDuration))
                    guard !Task.isCancelled else { return }

                    var reset = Transaction()
                    reset.disablesAnimations = true
                    withTransaction(reset) { offset = 0 }
                    try? await Task.sleep(for: .seconds(restDuration))
                }
            }
        }
        .frame(height: 34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }

    private var titleText: some View {
        Text(title)
            .font(.title3.weight(.bold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

private struct PlayerTitleWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct AudioRoutePicker: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))

            NativeAudioRoutePicker()
                .accessibilityLabel("AirPlay- oder Bluetooth-Ausgabe auswählen")
        }
        .frame(width: 40, height: 40)
        .contentShape(Rectangle())
    }
}

private struct NativeAudioRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView(frame: .zero)
        picker.prioritizesVideoDevices = false
        picker.tintColor = .secondaryLabel
        picker.activeTintColor = CASTRBrandPalette.uiLavender
        picker.backgroundColor = .clear
        picker.accessibilityLabel = "AirPlay- oder Bluetooth-Ausgabe auswählen"
        picker.accessibilityHint = "Öffnet die iOS-Auswahl für Audioausgabegeräte."
        return picker
    }

    func updateUIView(_ picker: AVRoutePickerView, context: Context) {
        picker.prioritizesVideoDevices = false
        picker.tintColor = .secondaryLabel
        picker.activeTintColor = CASTRBrandPalette.uiLavender
    }
}

private struct PodcastEpisodeExtrasView: View {
    let episode: PodcastEpisode
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @Environment(\.dismiss) private var dismiss
    @State private var chapters: [PodcastChapter] = []
    @State private var isLoadingChapters = false
    @State private var chapterError: String?
    private let catalog = PodcastCatalog()

    private var inlineChapters: [PodcastChapter] {
        episode.inlineChapters.isEmpty
            ? PodcastTimestampParser.chapters(in: episode.summary)
            : episode.inlineChapters
    }

    private var displayedChapters: [PodcastChapter] {
        chapters.isEmpty ? inlineChapters : chapters
    }

    private var currentChapterID: String? {
        displayedChapters.last(where: { $0.startTime <= playback.progress })?.id
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Shownotes") {
                    if ShowNotesFormatter.formatted(episode.summary).isEmpty {
                        Text("Für diese Folge gibt es keine Shownotes.")
                            .foregroundStyle(.secondary)
                    } else {
                        ShowNotesText(summary: episode.summary)
                    }
                    if let audioURL = episode.audioURL {
                        ShareLink(item: audioURL, subject: Text(episode.title)) {
                            Label("Folge teilen", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                if !episode.people.isEmpty {
                    Section("Mitwirkende") {
                        ForEach(episode.people) { person in
                            PodcastPersonRow(person: person)
                        }
                    }
                }

                if episode.chaptersURL != nil || !inlineChapters.isEmpty {
                    Section("Kapitel") {
                        if !displayedChapters.isEmpty {
                            ForEach(displayedChapters.indices, id: \.self) { index in
                                let chapter = displayedChapters[index]
                                ChapterTimelineRow(
                                    chapter: chapter,
                                    isCurrent: currentChapterID == chapter.id,
                                    isLast: index == displayedChapters.count - 1
                                ) {
                                    playback.seek(to: chapter.startTime)
                                    dismiss()
                                }
                            }
                        } else if isLoadingChapters {
                            ProgressView("Kapitel werden geladen…")
                        } else if let chapterError {
                            Text(chapterError).font(.footnote).foregroundStyle(.secondary)
                            Button("Erneut versuchen") { Task { await loadChapters() } }
                        } else if chapters.isEmpty {
                            Text("Dieser Feed enthält keine Kapitel.").foregroundStyle(.secondary)
                        }
                    }
                }

                if !episode.transcripts.isEmpty {
                    Section("Transkript") {
                        ForEach(episode.transcripts) { transcript in
                            NavigationLink {
                                PodcastTranscriptView(episode: episode, link: transcript)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(Self.transcriptTitle(transcript))
                                    if let language = transcript.language, !language.isEmpty {
                                        Text(language.uppercased()).font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(episode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }
                }
            }
            .task(id: episode.chaptersURL) {
                if episode.chaptersURL != nil { await loadChapters() }
            }
        }
    }

    @MainActor
    private func loadChapters() async {
        isLoadingChapters = true
        chapterError = nil
        defer { isLoadingChapters = false }
        do {
            chapters = try await catalog.chapters(for: episode)
            playback.registerChapters(chapters, for: episode)
        }
        catch { chapterError = "Kapitel konnten gerade nicht geladen werden." }
    }

    fileprivate static func timeLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private static func transcriptTitle(_ transcript: PodcastTranscriptLink) -> String {
        if transcript.relation == "captions" { return "Untertitel · \(transcript.mimeType)" }
        return "Transkript · \(transcript.mimeType)"
    }
}

private struct ChapterTimelineRow: View {
    let chapter: PodcastChapter
    let isCurrent: Bool
    let isLast: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 0) {
                    Circle()
                        .fill(isCurrent ? Color.accentColor : Color.secondary.opacity(0.5))
                        .frame(width: isCurrent ? 10 : 7, height: isCurrent ? 10 : 7)
                        .padding(.top, 5)
                    if !isLast {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.2))
                            .frame(width: 2, height: 43)
                    }
                }
                .frame(width: 12)

                HStack(spacing: 11) {
                    if let image = chapter.image {
                        ArtworkView(url: image, size: 48)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PodcastEpisodeExtrasView.timeLabel(chapter.startTime))
                            .font(.caption.monospacedDigit().weight(.medium))
                            .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
                        Text(chapter.title ?? "Kapitel")
                            .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "arrowtriangle.right.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 6)
                }
                .padding(.vertical, 5)
            }
            .frame(minHeight: 52, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(chapter.title ?? "Kapitel"), \(PodcastEpisodeExtrasView.timeLabel(chapter.startTime))\(isCurrent ? ", aktuell" : "")")
        .accessibilityHint("Springt zu diesem Kapitel")
    }
}

private struct PodcastPersonRow: View {
    let person: PodcastPerson

    private var initials: String {
        String(person.name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first))
            .uppercased()
    }

    private var roleLabel: String {
        switch person.role.lowercased() {
        case "host": "Host"
        case "guest": "Gast"
        case "producer": "Produktion"
        case "editor": "Redaktion"
        case "reporter": "Reporter:in"
        case "director": "Regie"
        default: person.role.capitalized
        }
    }

    var body: some View {
        HStack(spacing: 11) {
            Text(initials.isEmpty ? "•" : initials)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 38, height: 38)
                .background(Color.accentColor.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                Text(person.group.lowercased() == "cast" ? roleLabel : "\(roleLabel) · \(person.group.capitalized)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let profileURL = person.profileURL {
                Link(destination: profileURL) {
                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Profil von \(person.name) öffnen")
            }
        }
        .padding(.vertical, 3)
    }
}

private struct PodcastTranscriptView: View {
    let episode: PodcastEpisode
    let link: PodcastTranscriptLink
    @EnvironmentObject private var playback: PodcastPlaybackStore
    @State private var transcript = ""
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var searchText = ""
    private let catalog = PodcastCatalog()

    private var cues: [TranscriptCue] { Self.parseCues(transcript) }
    private var matchingCues: [TranscriptCue] {
        guard !searchText.isEmpty else { return cues }
        return cues.filter { $0.text.localizedCaseInsensitiveContains(searchText) }
    }
    private var activeCue: TranscriptCue? {
        cues.last(where: { $0.startTime <= playback.progress })
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Transkript wird geladen…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                ContentUnavailableView("Transkript nicht verfügbar", systemImage: "text.page", description: Text(errorMessage))
            } else if cues.isEmpty {
                ScrollView {
                    Text(transcript.strippingHTML)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding()
                }
            } else {
                ScrollViewReader { proxy in
                    List(matchingCues) { cue in
                        Button {
                            playback.seek(to: cue.startTime)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Text(Self.timeLabel(cue.startTime))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 46, alignment: .leading)
                                Text(cue.text)
                                    .font(.subheadline.weight(cue.id == activeCue?.id ? .semibold : .regular))
                                    .foregroundStyle(cue.id == activeCue?.id ? Color.accentColor : Color.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(cue.id)
                    }
                    .searchable(text: $searchText, prompt: "Transkript durchsuchen")
                    .onChange(of: activeCue?.id) { _, cueID in
                        guard searchText.isEmpty, let cueID else { return }
                        withAnimation(.easeInOut(duration: 0.24)) {
                            proxy.scrollTo(cueID, anchor: .center)
                        }
                    }
                }
            }
        }
        .navigationTitle("Transkript")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: link.id) { await loadTranscript() }
    }

    @MainActor
    private func loadTranscript() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do { transcript = try await catalog.transcript(for: link) }
        catch { errorMessage = "Der Anbieter hat das Transkript nicht bereitgestellt oder es ist nicht erreichbar." }
    }

    private static func parseCues(_ source: String) -> [TranscriptCue] {
        source.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .compactMap { block in
            let lines = block.components(separatedBy: .newlines)
            guard let timingLine = lines.first(where: { $0.contains("-->") }),
                  let start = timingLine.components(separatedBy: "-->").first,
                  let seconds = parseTimestamp(start.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
            let timingIndex = lines.firstIndex(of: timingLine) ?? 0
            let text = lines.dropFirst(timingIndex + 1)
                .joined(separator: " ")
                .strippingHTML
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return TranscriptCue(startTime: seconds, text: text)
        }
    }

    private static func parseTimestamp(_ rawValue: String) -> Double? {
        let components = rawValue.replacingOccurrences(of: ",", with: ".").split(separator: ":")
        guard !components.isEmpty else { return nil }
        var seconds = 0.0
        for component in components {
            guard let value = Double(component) else { return nil }
            seconds = seconds * 60 + value
        }
        return seconds.isFinite ? seconds : nil
    }

    private static func timeLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct TranscriptCue: Identifiable {
    let startTime: Double
    let text: String
    var id: String { "\(startTime)-\(text)" }
}

private struct ShowNotesText: View {
    let summary: String
    @State private var isExpanded = false

    private let collapsedCharacterLimit = 900

    private var text: String { ShowNotesFormatter.formatted(summary) }
    private var needsExpansion: Bool { text.count > collapsedCharacterLimit }

    private var visibleText: String {
        guard needsExpansion, !isExpanded else { return text }
        let cut = text.index(text.startIndex, offsetBy: collapsedCharacterLimit)
        let prefix = String(text[..<cut])
        if let whitespace = prefix.lastIndex(where: { $0.isWhitespace }) {
            return String(prefix[..<whitespace]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return prefix + "…"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(visibleText)
                .font(.subheadline)
                .lineSpacing(4)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if needsExpansion {
                Button(isExpanded ? "Weniger anzeigen" : "Mehr anzeigen") {
                    withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityHint(isExpanded ? "Klappt die Shownotes ein" : "Zeigt die vollständigen Shownotes")
            }
        }
        .padding(.vertical, 3)
    }
}

private enum ShowNotesFormatter {
    static func formatted(_ source: String) -> String {
        var value = source
            .replacingOccurrences(of: "<script[^>]*>.*?</script>", with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<style[^>]*>.*?</style>", with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "(?i)</(p|div|section|article|h[1-6]|blockquote)>\\s*", with: "\n\n", options: .regularExpression)
            .replacingOccurrences(of: "(?i)<li[^>]*>", with: "• ", options: .regularExpression)
            .replacingOccurrences(of: "(?i)</li>\\s*", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\r\\n?", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&#160;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
            .replacingOccurrences(of: "&quot;", with: "\"", options: .caseInsensitive)
            .replacingOccurrences(of: "&#39;", with: "'", options: .caseInsensitive)
            .replacingOccurrences(of: "&apos;", with: "'", options: .caseInsensitive)
            .replacingOccurrences(of: "&lt;", with: "<", options: .caseInsensitive)
            .replacingOccurrences(of: "&gt;", with: ">", options: .caseInsensitive)
            .replacingOccurrences(of: "&mdash;", with: "—", options: .caseInsensitive)
            .replacingOccurrences(of: "&ndash;", with: "–", options: .caseInsensitive)
            .replacingOccurrences(of: "&rsquo;", with: "’", options: .caseInsensitive)
            .replacingOccurrences(of: "&ldquo;", with: "“", options: .caseInsensitive)
            .replacingOccurrences(of: "&rdquo;", with: "”", options: .caseInsensitive)
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " *\\n *", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)

        if let range = value.range(of: #"(?i)\s*(timestamps?)\s*:"#, options: .regularExpression) {
            value.replaceSubrange(range, with: "\n\nZeitmarken:\n")
        }
        return value
    }
}

private struct PlayerPlayPauseControl: View {
    let isPlaying: Bool
    let isBuffering: Bool
    let showsConnectingOrb: Bool
    let reduceMotion: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var controlSize: CGFloat = 70

    private var symbol: String { isPlaying ? "pause.fill" : "play.fill" }

    var body: some View {
#if compiler(>=6.2)
        if #available(iOS 26, *) {
            controlGlyph
                .glassEffect(.regular.tint(CASTRBrandPalette.lavender.opacity(0.16)).interactive(), in: .circle)
                .shadow(color: CASTRBrandPalette.lavender.opacity(0.28), radius: 16, y: 0)
        } else {
            fallbackControl
        }
#else
        fallbackControl
#endif
    }

    private var controlGlyph: some View {
        ZStack {
            if showsConnectingOrb {
                PlaybackConnectingOrb(size: controlSize, preset: .px64)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 27, weight: .semibold))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            }
        }
        .frame(width: controlSize, height: controlSize)
        .foregroundStyle(.primary)
        .overlay {
            if isBuffering && !showsConnectingOrb {
                PlaybackBufferGlow(size: controlSize + 6)
            }
        }
    }

    private var fallbackControl: some View {
        controlGlyph
            .background(.ultraThinMaterial, in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1) }
            .shadow(color: CASTRBrandPalette.lavender.opacity(0.28), radius: 16, y: 0)
    }
}

private struct MiniPlayerMarqueeText: View {
    let text: String

    @ScaledMetric(relativeTo: .caption2) private var lineHeight: CGFloat = 16
    @State private var measuredTextWidth: CGFloat = 0
    @State private var cycleStart = Date()

    var body: some View {
        GeometryReader { geometry in
            let viewportWidth = geometry.size.width
            let shouldScroll = measuredTextWidth > viewportWidth + 1

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !shouldScroll)) { timeline in
                let state = marqueeState(at: timeline.date, viewportWidth: viewportWidth)

                Text(text)
                    .font(.caption2.monospacedDigit())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .background {
                        GeometryReader { textGeometry in
                            Color.clear.preference(key: MiniPlayerTextWidthKey.self, value: textGeometry.size.width)
                        }
                    }
                    .offset(x: -state.offset)
                    .opacity(state.opacity)
                    .frame(width: max(measuredTextWidth, viewportWidth), height: lineHeight, alignment: .leading)
                    .frame(width: viewportWidth, height: lineHeight, alignment: .leading)
                    .clipped()
                    .accessibilityLabel(text)
            }
            .onPreferenceChange(MiniPlayerTextWidthKey.self) { width in
                guard abs(width - measuredTextWidth) > 0.5 else { return }
                measuredTextWidth = width
                cycleStart = Date()
            }
            .onChange(of: text) { _, _ in
                cycleStart = Date()
            }
        }
        .frame(height: lineHeight)
    }

    private func marqueeState(at date: Date, viewportWidth: CGFloat) -> (offset: CGFloat, opacity: Double) {
        let distance = max(0, measuredTextWidth - viewportWidth)
        guard distance > 1 else { return (0, 1) }

        let startPause: TimeInterval = 2.4
        let endPause: TimeInterval = 2.0
        let resetFade: TimeInterval = 0.35
        let travelDuration = TimeInterval(distance / 22)
        let cycleDuration = startPause + travelDuration + endPause + resetFade
        let elapsed = max(0, date.timeIntervalSince(cycleStart)).truncatingRemainder(dividingBy: cycleDuration)

        if elapsed < startPause {
            return (0, 1)
        }

        let travelEnd = startPause + travelDuration
        if elapsed < travelEnd {
            let progress = (elapsed - startPause) / travelDuration
            return (distance * progress, 1)
        }

        let fadeStart = travelEnd + endPause
        if elapsed < fadeStart {
            return (distance, 1)
        }

        let fadeProgress = (elapsed - fadeStart) / resetFade
        return (distance, max(0, 1 - fadeProgress))
    }
}

private struct MiniPlayerTextWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct MiniPlayerPlaybackControl: View {
    let isPlaying: Bool
    let isBuffering: Bool
    let showsConnectingOrb: Bool
    let reduceMotion: Bool
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 18
    private var orbDisplaySize: Double { Double(iconSize) }

    var body: some View {
        ZStack {
            if showsConnectingOrb {
                PlaybackConnectingOrb(size: iconSize, preset: .px20)
            } else {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: iconSize, weight: .semibold))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .foregroundStyle(.primary)
            }
        }
        .frame(width: 44, height: 44)
        .overlay {
            if isBuffering && !showsConnectingOrb {
                PlaybackBufferGlow(size: 46)
            }
        }
    }
}

private struct PlaybackBufferGlow: View {
    let size: CGFloat

    private let cyan = Color(red: 0.29, green: 0.73, blue: 0.82)
    private let plum = CASTRBrandPalette.lavender

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let rotation = (time.truncatingRemainder(dividingBy: 1.7) / 1.7) * 360
            let pulse = 0.58 + 0.28 * (0.5 + 0.5 * sin(time * 2.2))

            ZStack {
                Circle().stroke(.white.opacity(0.1), lineWidth: 1)
                Circle()
                    .trim(from: 0.04, to: 0.34)
                    .stroke(
                        AngularGradient(
                            colors: [.clear, cyan.opacity(pulse * 0.55), plum.opacity(pulse), cyan.opacity(pulse * 0.85), .clear],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: max(1.5, size * 0.035), lineCap: .round)
                    )
                    .shadow(color: cyan.opacity(pulse * 0.55), radius: max(3, size * 0.08))
                    .rotationEffect(.degrees(rotation))
            }
            .padding(size * 0.06)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct PlaybackConnectingOrb: View {
    let size: CGFloat
    let preset: OrbSize

    var body: some View {
        ThinkingOrb(state: .connecting, size: preset, displaySize: Double(size))
            .frame(width: size, height: size)
            .overlay {
                PlaybackBufferGlow(size: size + 6)
            }
    }
}

private extension String {
    var strippingHTML: String {
        replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
