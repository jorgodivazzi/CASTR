# CASTR

**A focused podcast player for iPhone, built around open RSS feeds.**

[English](README.md) · [Deutsch](README.de.md)

CASTR helps you discover public podcasts, stream episodes directly from their publishers, and keep your listening library on your device.

## Features

- **Discover podcasts:** Search Podcast Index when credentials are configured, with Apple Podcasts Search as a no-key fallback. Add a public RSS feed directly.
- **Language filters:** Browse German and English results. When a catalog or feed does not provide a usable language, that podcast appears in both filters so it remains discoverable.
- **Stream and resume:** Play audio from each publisher's RSS enclosure, with a persistent queue and a saved position for each episode.
- **Playback controls:** Set playback speed and skip intervals, configure per-show intro and outro skips, and use a sleep timer.
- **Episode details:** Read show notes, jump between chapters, load linked transcripts on demand, and share episode links.
- **Offline listening:** Download individual episodes to the device, see their storage use, and remove them individually or in bulk.
- **Apple integrations:** Use Now Playing controls on the Lock Screen and in Control Center. CASTR also includes a CarPlay audio experience, subject to Apple's entitlement and provisioning requirements.
- **Optional Bitcoin ticker:** Show a Bitcoin price in the app header and choose a built-in or custom price source in Settings.

## How CASTR handles podcasts

Podcast Index and Apple Search are discovery catalogs. Episodes and audio still come from the podcast's own public RSS feed. CASTR streams the publisher's audio directly; it does not proxy or host podcast audio.

The app has no account, analytics SDK, advertising ID, or CASTR-generated user identifier. Requests use standard iOS networking, and CASTR does not override or block system VPN routing. Direct requests reveal the device's public IP address and request timing to the catalog, feed, artwork, and audio providers. Podcast and library data are not sent with the optional price request.

1. Open CASTR.xcodeproj in Xcode.
2. Select the CASTR scheme and an iOS Simulator or connected iPhone.
3. Choose a development team under Signing & Capabilities if Xcode requests one, then run the app.

Podcast Index search is optional. To enable it locally, copy CASTR/Secrets.xcconfig.example to CASTR/Secrets.xcconfig and add the API key and secret. The local secrets file is ignored by Git. Without credentials, podcast search falls back to Apple's public iTunes Search API.

To upload through the manual TestFlight workflow, configure the repository secrets APPLE_TEAM_ID, ASC_API_KEY_ID, ASC_API_ISSUER_ID, ASC_API_KEY_P8, PODCAST_INDEX_KEY, and PODCAST_INDEX_SECRET. Never commit API keys or the App Store Connect private key. Podcast Index credentials embedded in an app binary can be extracted by a determined user.

## CarPlay availability

CarPlay support in a development build depends on a compatible simulator or device configuration. App Store distribution requires Apple's CarPlay Audio entitlement and a matching provisioning profile. Apple must approve this capability for the app; until then, the CarPlay scene cannot be included in a signed production release. See [Apple's CarPlay entitlement instructions](https://developer.apple.com/documentation/carplay/requesting-carplay-entitlements).

## Offline storage

Downloaded episodes are stored individually in the app's local Application Support area. They stay on the device until removed by the user. The library shows the combined download size and supports per-episode and bulk deletion. Feed refreshes can flag a saved episode that is no longer listed while keeping its offline copy available.

## Project structure

The iOS app is implemented in SwiftUI. Podcast search, RSS parsing, playback, downloads, and Apple system integrations are kept in the app. CASTR does not require a CASTR-owned account or backend.
