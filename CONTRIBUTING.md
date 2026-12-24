# Contributing

Bug reports, focused fixes, and improvements to the documentation are welcome.

## Get started

1. Read the [development guide](docs/development.md) and open the project in Xcode.
2. Search existing issues before opening a new one. For a bug, include the app version or commit, iOS version, steps to reproduce, and expected behavior.
3. Create a branch for your change. Keep the scope focused and explain the behavior you changed in the pull request.
4. Build the app when possible and describe the checks you ran. If you could not build or test, say so in the pull request.

## Project conventions

- Follow the existing Swift and SwiftUI style in the file you change.
- Preserve local library data and playback behavior when changing persistence.
- Avoid adding network requests or collecting user data without documenting the purpose and privacy impact.
- Never include API secrets, signing certificates, provisioning profiles, or private podcast URLs in an issue or pull request.

For security-sensitive reports, follow [SECURITY.md](SECURITY.md).
