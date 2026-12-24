# Development

## Local setup

Use a Mac with a recent Xcode installation and an iOS 17 or newer simulator. Open `CASTR.xcodeproj`, select the `CASTR` scheme, and build for a simulator. Xcode needs network access to resolve [Libraries.dev](https://github.com/Jakubantalik/Libraries.dev).

The app works without Podcast Index credentials. To enable that catalog, copy `CASTR/Secrets.xcconfig.example` to `CASTR/Secrets.xcconfig` and fill in the two values. The local file is ignored by Git. Never commit credentials or distribute a build containing secrets you need to keep private.

## Device signing and CarPlay

For a device build, select your own development team and a unique bundle identifier in **Signing & Capabilities**. The repository’s release signing settings and TestFlight workflow are specific to the maintainer’s App Store Connect app.

The project includes the CarPlay audio entitlement. Apple must approve it for the App ID and the provisioning profile must include it. If you only need an iPhone development build without CarPlay, use a local signing configuration that omits the CarPlay entitlement. Keep such local changes out of unrelated pull requests.

If you change the background refresh identifier for a fork, keep `PodcastEpisodeNotifications.backgroundTaskIdentifier` and `BGTaskSchedulerPermittedIdentifiers` in `Info.plist` in sync.

See [Apple’s CarPlay guidance](https://developer.apple.com/documentation/carplay/requesting-carplay-entitlements) and [running on devices](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices).

## Manual checks

There is no automated test target in the current Xcode project. After a relevant change, build the app and check the affected flows. Useful smoke checks include

- Search without a Podcast Index key, add an RSS feed, and open an episode.
- Play, pause, seek, queue another episode, and reopen the app to check resume.
- Download an episode, play it offline, and remove the download.
- Import and export a small OPML file. Check that the library remains usable.
- Check chapter and transcript links where the feed provides them.
- Check Lock Screen controls on a device. CarPlay requires an approved setup.

## TestFlight

The [manual workflow](../.github/workflows/testflight.yml) runs only on `main` and uploads to App Store Connect. It expects maintainer-controlled signing assets and the following repository secrets.

- `APPLE_TEAM_ID`, `APPLE_CERTIFICATE_P12`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_PROVISIONING_PROFILE`
- `ASC_API_KEY_ID`, `ASC_API_ISSUER_ID`, `ASC_API_KEY_P8`
- `PODCAST_INDEX_KEY`, `PODCAST_INDEX_SECRET`

The workflow also contains app-specific bundle and provisioning settings. Forks must adapt them to their own app and approved capabilities before use.

## Experimental xtool builds

[xtool](https://xtool.sh/) 2.0 beta adds Xcode project support. On Windows it runs through WSL and requires an installed Swift toolchain and Apple SDK setup. Follow the [upstream installation guide](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/Installation-Linux.md) and review the [release notes](https://github.com/xtool-org/xtool/releases) for platform limitations.

After setup, try `xtool dev build` from the repository root with a compatible 2.0 beta. Verify asset catalogs, package resources, Metal shaders, entitlements, and signing in the resulting build. CASTR has not yet been verified with xtool. Device installation also requires a trusted device connection and appropriate signing.
