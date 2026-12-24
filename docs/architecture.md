# Architecture

CASTR is a native iOS app. The SwiftUI interface shares library, playback, and download state through the services created in `CASTRApp.swift`. Podcast catalogs help find feeds. The feeds themselves provide episode and media information.

## Source map

| File | Responsibility |
| --- | --- |
| [CASTRApp.swift](../CASTR/CASTRApp.swift) | App entry point, shared services, scene lifecycle, and launch view. |
| [ContentView.swift](../CASTR/ContentView.swift) | Discovery, library, settings, episode details, and player views. |
| [PodcastModels.swift](../CASTR/PodcastModels.swift) | Podcast and episode models, chapter timestamps, and OPML support. |
| [PodcastCatalog.swift](../CASTR/PodcastCatalog.swift) | Catalog search, RSS parsing, and feed metadata. |
| [PodcastStores.swift](../CASTR/PodcastStores.swift) | Library persistence, playback state, system playback controls, and optional episode notifications. |
| [PodcastDownloads.swift](../CASTR/PodcastDownloads.swift) | Offline episode files and download management. |
| [PrivacyNetwork.swift](../CASTR/PrivacyNetwork.swift) | Network session configuration and in-memory artwork cache. |
| [CarPlaySceneDelegate.swift](../CASTR/CarPlaySceneDelegate.swift) | CarPlay audio scene and templates. |
| [CryptoPrice.swift](../CASTR/CryptoPrice.swift) | Optional price sources, ticker, and settings. |

## Data flow

1. Discovery uses Podcast Index when credentials are configured and Apple Search otherwise. A direct RSS URL can also be added.
2. The catalog code reads the publisher’s feed and maps metadata to podcast and episode models.
3. The playback store streams an episode’s media URL with AVPlayer or uses a saved download. It also maintains playback state and system controls.
4. The library and playback stores persist state locally with UserDefaults. Offline audio files live in the app’s Application Support directory.

Notification refresh is scheduled through iOS background tasks when enabled. The system decides when background work runs. CarPlay availability depends on Apple’s entitlement and provisioning requirements.

## Dependencies

The Xcode project uses ThinkingOrbsKit and BorderBeamKit from [Libraries.dev](https://github.com/Jakubantalik/Libraries.dev). The resolved revision is recorded in [Package.resolved](../CASTR.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved). Review that project’s license and any separately licensed assets when updating dependencies.
