# CASTR project handoff

## Origin and scope
CASTR is a new, independent iOS podcast player project. It is not a GÜYM feature and must not import or depend on GÜYM app code. The project should live in its own folder, Xcode project, Codex work thread, private GitHub repository, and App Store Connect app record.

## Product direction
- Keep the app basic, calm, understated, and minimal.
- Treat the podcast source/provider and exact streaming format as open until the user confirms them.
- Keep the source adapter replaceable. The current public iTunes Search + RSS implementation is only a prototype path, not a locked product decision.

## Data and offline policy
- Do not add a CASTR-owned backend or cloud storage without a separate product decision.
- Keep only necessary app data on device.
- Whether episode playback is stream-only or supports optional offline copies remains undecided.
- Never retain downloaded episode audio indefinitely. If offline copies are implemented, expire them within 28 days and provide a settings action to delete saved episodes immediately.
- Streaming over HTTPS uses each provider's TLS certificates. CASTR does not need its own streaming certificates.

## Current setup
- Local project: this repository
- Private repository: https://github.com/jorgodivazzi/CASTR
- Bundle ID: `com.jorgodivazzi.castr`
- Apple Team ID: `FM494V4PX2`
- App Store Connect app: CASTR (ID `6829717758`)
- Xcode project/scheme: `CASTR.xcodeproj` / `CASTR`
- A manual TestFlight upload workflow is present at `.github/workflows/testflight.yml`.

## TestFlight secrets required later
Before running the manual workflow, add the following GitHub repository secrets. Do not commit private credentials or certificates:
- `APPLE_TEAM_ID`
- `ASC_API_KEY_ID`
- `ASC_API_ISSUER_ID`
- `ASC_API_KEY_P8`

An App Store Connect API key was intentionally not generated or saved during project setup.

## First development follow-up
Confirm the user's podcast source/provider and supported stream format. Then decide whether episode downloads are needed and implement the corresponding retention/deletion behavior before enabling offline caching.
