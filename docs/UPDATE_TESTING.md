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

## Settings regression checks

1. In Light appearance, open **Customize Menu…** directly from the menu bar. Resize Settings to its smallest size, then make it tall. Scroll the sidebar and the command list to both ends. The search field, segmented control, list actions, and title bar should stay visible. Repeat in Dark appearance.
2. Select a command. Use ⌥↓, then ⌥↑. Confirm the same command stays selected and returns to its original position. Reopen Settings to check persistence. Use a disposable profile to test Reset to Defaults.
3. Press ⌘F, type VideoPress, and press Return. The WordPress section should appear in Cloud. Search for a command-line AI provider and check that its disclosure opens. Test ⌘[ and ⌘] between pages.
4. On a clean profile, inspect Cloudup at the smallest window width. The email example belongs inside the field. Switch sign-in methods. The token field must start empty, and previously revealed passwords must be masked. Use test credentials only.
5. Check Permissions before granting microphone or camera access. The first action should be Grant Access. Reopening the page must never request either permission on its own.
6. With test cloud storage configured, hide Upload on Quick Access. Open a disposable image and an ordinary video in their editors. Both should keep the upload action. A video project must still require a rendered export.
7. Press and hold a sidebar row with the mouse. Selection should move before release, with one Back step per change. Repeat with the arrow keys. Switch away from a search result immediately and check that the next page does not scroll or flash. Reopen Settings after closing the window and check that the last page is restored.
8. Visit all pages, then cycle through them again in the same window. Measure first visits and repeat visits separately on the same Mac and build configuration. Check that the Capture and Quick Access previews stop when you leave the page. Close the window to release the saved pages. Verify that leaving Cloud and returning requires reopening credential editing.
