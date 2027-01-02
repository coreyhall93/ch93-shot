<img src="artwork/CH93Shot.png" width="112" height="112" alt="CH93 Shot capture frame">

# CH93 Shot

Capture, mark up, and share screenshots and recordings from the Mac menu bar. CH93 Shot runs on macOS 13 or later. You can use it entirely locally or connect your own storage, including Cloudup.

## Try it on your Mac

Open `CH93Shot.xcodeproj` in Xcode and press ⌘R. For a local Release build, run these commands in the repository root.

```bash
xcodebuild -project CH93Shot.xcodeproj -scheme CH93Shot -configuration Release -destination 'platform=macOS' -derivedDataPath build/Local CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO build
open 'build/Local/Build/Products/Release/CH93 Shot.app'
```

Grant screen recording access when macOS asks. Enable the microphone or camera only if you use them. Check **Settings → Shortcuts** for conflicts with macOS and other capture tools. Shared builds require separate [signing and notarization](docs/RELEASES.md). Updates are manual.

1. Press **⇧⌘4** for an area or **⇧⌘3** for a full screen. Drag the Quick Access card into another app, or open it to annotate.
2. In **Settings → Capture → General**, choose separate actions for screenshots and recordings. You can pin screenshots, open the video editor after recording, or choose where to save.
3. Closed a card by mistake? Choose **Reopen Last Closed Capture** from the menu bar while the file is available, or open History with **⇧⌘H**.

## Customize the menu

Choose **Customize Menu…** from the CH93 Shot menu or open **Settings → Menu Bar → Menu Items**. Drag a command anywhere, double-click to rename it, or select it and press **⌥↑** or **⌥↓** to move it. **Remove** hides a command and leaves its shortcut working. **Add Item** inserts a command after the selected row. Use **Divider Above** to group commands, or **Sort by Name** for one alphabetical list.

New menus start with common capture and editing actions. **Add Item** also offers application capture and recording, subject capture, smart element capture, delayed fullscreen, Screen Memory, and Restart Onboarding. Existing custom layouts stay in place. **Reset to Defaults** replaces the current layout with the shorter menu.

## Optional editing with Ask AI

In Annotate, try asking to highlight a word in a screenshot. In the Video Editor, try asking to trim the first five seconds. You can capture, edit, and share without setting up AI.

In **Settings → Ask AI**, Automatic uses Apple Intelligence on this Mac when available. External providers require a separate choice. Review the sharing prompt before using one. Turning off images still allows prompts, recognized text, timelines, and transcripts to reach the provider.

## Share with Cloudup

Select **Settings → Cloud → Cloudup**, connect your account, and choose your preferred link style. Test with a nonsensitive image. To hide private information, leave automatic uploads off, redact the image in Annotate, and press **⌘U** to upload the edited copy.

Choose **Share Page** to send a link right away. **Direct File** is useful for embeds, but the file can take a minute to become available. If Cloudup has not provided a file URL after a few checks, CH93 Shot copies the share page. A direct link can also keep working briefly after you delete the upload.

**Automatic uploads send the original before you can redact it.** This is an opt-in setting for each capture type. Saving a new cloud configuration turns it off. Editing a local copy cannot recall a previously shared link. For providers with web-only deletion, use the provider’s site to delete the upload before clearing its local history entry.

## Share with WordPress

Use **Settings → Cloud → WordPress** to connect a site. Pick the globe in an editor or choose **Upload to WordPress** from Quick Access or History. Each choice applies to one capture. Cloudup and your other cloud settings stay in place. See the [WordPress setup guide](docs/WORDPRESS.md) for PressShot folders, tags, expiring links, and VideoPress uploads.

## Capture, redact, and document

- In **Scrolling Capture**, select **←**, **↓**, or **→** before you start. Scroll manually or use **Auto Scroll**.
- In **Annotate**, select **Blur → Mask Text** and drag over text. The whole area stays covered until Apple Vision finds lines to mask. Review the result at full size. Text recognition can miss a line.
- In the video editor, pause on the first sensitive frame, choose **Redactions** in the left rail, and drag over the footage. Adjust when the mask ends, or cover the whole clip. Check each cut, zoom, and transition. **Share the rendered video.** Editable projects include the original footage. A mask hides pixels and leaves speech intact. Mute the video to remove audio.
- Press **⇧⌘N** in the video editor for **Recording notes**. Generate a local transcript, review recorded click steps, and search text from sampled frames or timeline bookmarks. Select the text and frames to include, then save Markdown. Notes use the edited video. The Mac may need a speech model. Some Markdown readers hide embedded pictures.

In a regular video editor window, the cloud button and **⌘U** render the current edit before uploading. Project windows use **Export**. Quick Access and History use the saved file. Review the output before sharing anything sensitive.

## Features

- **Capture**
  - Full screen, selected area, repeat last area, app window, active window, Smart Element, freeze-screen area capture, delayed self-timer, and auto-scrolling capture with live preview.
  - Hide desktop icons and widgets automatically during capture and recording.
  - Built-in Apple Vision OCR (or an OpenAI-compatible endpoint), pixel color picker (HEX, RGB, HSL, HSB, CMYK, OKLCH, SwiftUI), object cutout, and Screen Ruler.
  - Flexible save behavior: auto-save to export folder, keep temporary in Quick Access, or Ask Where to Save.
- **Record and Video Editor**
  - Record full screen, area, or app window with optional system audio, microphone, webcam/Continuity Camera overlay, mouse-click and keystroke highlights, live annotations, pause/resume, and GIF export.
  - Built-in video editor with trim, smooth zoom segments, speed segments, and Follow Mouse.
- **Annotate and Edit**
  - Arrows, shapes, text, highlighter, step counters, spotlight, blur, pixelate, on-device PII redaction, magnifier, stamps, measure tool, watermarks, crop, background/wallpaper framing, 3D mockups, and image combining.
- **Quick Access, Pinning, and History**
  - Floating Quick Access cards to copy, edit, drag, upload, or collapse to screen edge.
  - Pin screenshots on screen with adjustable opacity (20% to 100%), zoom presets, and click-through Lock mode.
  - Searchable local capture history.
- **Cloud Upload (including Cloudup.com)**
  - Native **Cloudup.com** integration supporting screenshots, GIFs, and recordings up to 200 MB. Sign in with your Cloudup account (exchanging credentials once for a Keychain-stored device token; password is never saved) or an OAuth Bearer token, and pick Share Page (`cloudup.com/i...`), Direct File (`cldup.com/...`), or Stream Page (`cloudup.com/c...`).
  - Also supports AWS S3, Cloudflare R2, Google Drive, imgbb, and custom ShareX-style HTTP uploaders.
  - [Cloud settings and upload behavior](docs/CLOUD.md) cover manual sharing, automatic uploads, and provider-specific deletion.
- **Automations, CLI, and URL Scheme**
  - Build multi-step capture pipelines in **Settings -> Automations** and trigger them via shortcuts, menu bar, Finder Quick Actions, Apple Shortcuts, CLI, or `ch93shot://` URLs.

## Shortcuts

| Action | Shortcut |
| --- | --- |
| All-in-One capture | `⌥⇧A` |
| Fullscreen screenshot | `⇧⌘3` |
| Area screenshot | `⇧⌘4` |
| Repeat last area screenshot | `⌃⌘⇧4` |
| Area screenshot + inline annotate | `⇧⌘7` |
| Active window capture | `⇧⌘9` |
| Scrolling screenshot | `⇧⌘6` |
| Screen recording (start/stop) | `⇧⌘5` |
| OCR text capture | `⇧⌘2` |
| Object cutout capture | `⇧⌘1` |
| Smart element capture | `⌥⇧4` |
| Screen ruler | `⌥⇧M` |
| Open Annotate | `⇧⌘A` |
| Open Video Editor | `⇧⌘E` |
| Open Cloud Uploads | `⇧⌘L` |
| Show shortcuts list | `⇧⌘K` |
| History panel toggle | `⇧⌘H` |

## Command Line Tool

The `ch93shot` helper is bundled at `/Applications/CH93 Shot.app/Contents/Helpers/ch93shot`. Install it onto your `PATH` from **Settings -> Command Line -> Install**.

```bash
ch93shot list windows --app Safari
ch93shot capture window --app Safari --max-dimension 1568 -o shot.png
ch93shot capture area --rect 0,0,800,600 -o area.png
ch93shot record screen --duration 10 -o demo.mov
```

See [docs/CLI.md](docs/CLI.md) and [docs/SHORTCUTS.md](docs/SHORTCUTS.md) for the full CLI and `ch93shot://` URL scheme reference.

## Privacy and Security

Built-in OCR uses Apple Vision on your Mac. Cloud uploads and optional remote OCR send content to the service you choose. A custom automation can also transmit files. Review imported steps before enabling them. See [security and privacy](SECURITY.md).

## Acknowledgments

Forked from [Snapzy](https://github.com/duongductrong/Snapzy) (BSD 3-Clause) and inspired by [CleanShot X](https://cleanshot.com/).

## License

CH93 Shot uses the [BSD 3-Clause License](LICENSE). The separate, optional [WordPress helper](integrations/wordpress/ch93-shot-source.php) is GPL-2.0-or-later.
