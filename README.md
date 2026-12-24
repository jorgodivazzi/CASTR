<p align="center">
  <img src="CASTR/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="CASTR app icon" width="96" height="96">
</p>

<h1 align="center">CASTR</h1>

<p align="center">An independent iOS podcast player built around public RSS feeds.</p>
<p align="center"><a href="README.md">English</a> · <a href="README.de.md">Deutsch</a></p>

CASTR lets you discover podcasts, stream episodes directly from publishers, and keep your listening library on your device. It is a SwiftUI app with no CASTR account or hosted backend.

## Features

- Discover shows through Podcast Index when configured, or Apple Podcasts Search without a key. Add a public RSS feed directly.
- Filter discovery by German or English. Shows without a usable language tag appear in both filters.
- Stream, queue, and resume episodes. Adjust playback speed and skip intervals, set per-show intro and outro skips, or use a sleep timer.
- Read show notes, navigate chapters, load linked transcripts, and share episode links.
- Download episodes for offline listening and manage storage. Import or export subscriptions with OPML.
- Use Lock Screen and Control Center playback controls. CarPlay audio support requires the appropriate Apple entitlement and provisioning.
- Optionally display a Bitcoin price from the built-in source or a custom HTTPS endpoint.

## Get started

You need a Mac with a recent Xcode installation and an iOS 17 or newer simulator or device. The project resolves its Swift package dependency over the network.

1. Clone the repository and open `CASTR.xcodeproj` in Xcode.
2. Select the `CASTR` scheme and an iOS simulator.
3. Build and run. No Podcast Index credentials are required.

For a physical device, choose your own development team and a unique bundle identifier under **Signing & Capabilities**. The project includes the CarPlay audio entitlement, which requires an approved profile for signed device builds. See [development notes](docs/development.md) for signing and optional configuration.

### Optional Podcast Index search

Copy `CASTR/Secrets.xcconfig.example` to `CASTR/Secrets.xcconfig` and enter your Podcast Index key and secret. The local file is ignored by Git. Without it, search uses Apple Podcasts Search.

Credentials embedded in an app can be extracted from its binary. Keep local secrets out of commits and consider that limitation before distributing a build.

## Privacy and network access

Podcast Index and Apple Search are discovery services. Episodes and audio are fetched from publishers’ public feeds and media URLs. CASTR does not proxy podcast audio. Direct requests can reveal your public IP address and request timing to the services and publishers contacted. System VPN routing remains in effect.

The app does not require an account or include an analytics SDK or advertising ID. Library data is stored locally. The optional price request does not include podcast or library data. See [security and reporting](SECURITY.md) for sensitive reports.

## Project guide

- [Architecture and source map](docs/architecture.md)
- [Development, signing, and manual checks](docs/development.md)
- [Contributing](CONTRIBUTING.md)
- [Security reporting](SECURITY.md)
- [MIT license](LICENSE)

The [TestFlight workflow](.github/workflows/testflight.yml) is a manual, maintainer-oriented upload workflow. It requires the project’s signing and App Store Connect secrets.

## License

CASTR is available under the [MIT license](LICENSE). Third-party dependencies and podcast content remain subject to their own terms.
