# Security reporting

Please avoid posting exploitable details, credentials, private feed URLs, or personal data in public issues.

If the repository offers **Security → Report a vulnerability**, use that private reporting channel. If it is unavailable, contact the maintainer through their [GitHub profile](https://github.com/jorgodivazzi) to arrange a private channel. A public issue can request contact without disclosing the vulnerability.

Include the affected commit or version, the impact, and minimal reproduction steps once a private channel is available.

## Credentials and third-party services

Keep `Secrets.xcconfig`, Apple signing material, and App Store Connect keys out of Git. Podcast Index credentials embedded in a distributed app can be recovered from the binary. Rotate any credentials that have been exposed.

Podcast feeds, artwork, transcripts, audio, and optional price endpoints come from external providers. Avoid sharing sensitive URLs in bug reports or screenshots.
