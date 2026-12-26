# Package CH93 Shot for macOS

Use a clean checkout, confirm the marketing version and build number in the Xcode project, and run the [build and tests](BUILD.md). Build the universal Release app first. The package script signs a temporary copy and leaves the input app intact.

## Sign a local candidate

```bash
security find-identity -v -p codesigning
export SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)'
scripts/package-macos.sh 'build/Universal/Build/Products/Release/CH93 Shot.app'
```

The script checks the bundle ID, app icon, notices, runtime imports, and both architectures. It signs the helper before the app, requires a timestamp and hardened runtime on each, and verifies the extracted ZIP. It writes a `-signed.zip` and a SHA-256 file under `build/packages`. This step uses Apple's timestamp service. Keep this build for local testing.

## Prepare a download

To submit a build to Apple, use an existing Keychain profile for the same developer team and pass its name explicitly. Keep credentials out of Git.

```bash
scripts/package-macos.sh 'build/Universal/Build/Products/Release/CH93 Shot.app' --notarize 'PROFILE_NAME'
```

The script waits for Apple's response, staples and validates the ticket, and runs Gatekeeper before writing a `-notarized.zip` and its checksum. Follow [the distribution checks](UPDATE_TESTING.md) on the finished artifact. Publish only a verified notarized ZIP and its matching checksum. The script never publishes a release.

Users install updates manually. The helper travels with the app. Fork maintainers who sign with another team must change the team requirement in `install.sh` before distributing their fork.
