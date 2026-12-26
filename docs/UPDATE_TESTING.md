# Check a macOS package

1. In the directory with the ZIP and its checksum, run `shasum -a 256 -c <filename>.zip.sha256` with the actual filename.
2. Extract the ZIP into a new folder. Run the checks below from that folder.
3. Download the release candidate onto a second Mac and open it from Applications with normal Gatekeeper settings. Test a clean install and replacement of a previous build. Keep a backup and leave quarantine intact.
4. Check the icon in Finder, launch the app, and confirm its version in Settings → About. Check shortcut conflicts before enabling global shortcuts.
5. Use a disposable image for annotation, redaction, copying, and restoring a closed Quick Access card. Confirm that uploads are off until explicitly enabled. Use a test account and a nonsensitive fixture for any live transfer.
6. Try a short recording with a pause and resume. Check the saved movie and GIF, including audio sync, and confirm the CLI still resolves after replacement.

```bash
app='CH93 Shot.app'
codesign --verify --deep --strict --verbose=2 "$app"
codesign -dv --verbose=4 "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"
"$app/Contents/Helpers/ch93shot" --help
```

A signed candidate without a stapled ticket is still in testing. Stop before distribution if any check fails.
