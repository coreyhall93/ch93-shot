<div align="center">
  <h1>CH93 Shot</h1>
  <p><strong>Open-source native macOS screenshots, screen recording, annotation, editing, and Cloudup.com sharing from the menu bar.</strong></p>

  <p>
    Built with <a href="https://developer.apple.com/xcode/swiftui/">SwiftUI</a>,
    <a href="https://developer.apple.com/documentation/appkit">AppKit</a>,
    <a href="https://developer.apple.com/documentation/screencapturekit">ScreenCaptureKit</a>,
    and <a href="https://developer.apple.com/documentation/vision">Vision</a>.
  </p>

  <p>
    Originally forked from <a href="https://github.com/duongductrong/Snapzy">Snapzy</a> (BSD 3-Clause).
  </p>
</div>

CH93 Shot is a native macOS menu-bar app for screenshots, screen recording, annotation, editing, and cloud sharing (including native Cloudup.com uploads). Requires macOS 13.0 or later.

## Build from source

~~~bash
xcodebuild -project CH93Shot.xcodeproj -scheme CH93Shot -configuration Release CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO build
~~~

Move `CH93 Shot.app` to `/Applications`, launch it, and grant Screen Recording permission when prompted. Microphone and Camera permissions are needed only for those recording inputs.

## Quick Start

1. Press ⇧⌘4 to capture an area or ⇧⌘3 for a fullscreen screenshot.
2. Use the Quick Access card to copy, annotate, edit, drag, or upload the result.
3. Open History to find and reuse recent screenshots, videos, and GIFs.

## What CH93 Shot can do

- **Capture**
  - Capture the full screen, a selected area, an app window, or a Smart Element. Capture already-open third-party menu-bar popovers; stitch scrolling content into one image with a live preview.
  - Extract text with built-in Apple Vision OCR or a configured OpenAI-compatible endpoint. Pick a pixel with the live loupe and copy it as HEX, RGB, HSL, HSB, CMYK, OKLCH, or SwiftUI; cut out a subject with optional safe auto-crop.
  - Measure gaps and sizes on screen with the Screen Ruler: hover between edges, drag a box that snaps to content, pin measurements, copy them, or save a screenshot with them drawn on.
  - Choose whether screenshots and recordings auto-save to your export folder, stay temporary in Quick Access, or open a Save dialog (**Ask Where to Save**) to pick a name and folder for each capture.
- **Record**
  - Record the screen or an app as video with optional system audio and microphone input, or save a recording as a GIF.
  - Add a camera overlay, including iPhone Continuity Camera, mouse-click and keystroke highlights, or live annotations.
- **Annotate and edit**
  - Add arrows, shapes, text, watermarks, blur, and pixelation. Detect and redact sensitive data on-device.
  - Measure distances and sizes in the image with the Measure tool (`U`): editable measurements that export with it.
  - Drop stamps with the Stamp tool (`G`): designed sticker badges like Approved, LGTM or Bug, emoji, or your own image, with a sticker outline and soft shadow.
  - Crop images, remove backgrounds, and create 3D mockups. Trim clips, add zoom or speed segments, and use Follow Mouse to keep the cursor in view.
- **Quick Access and History**
  - Copy, edit, drag, or upload captures from their floating Quick Access cards; pin screenshots on screen with adjustable opacity (20% to 100%) and click-through lock mode.
  - Search screenshots, videos, and GIFs by filename, type, or time, then reopen them in the editors.
- **Cloud Upload**
  - Upload from Quick Access, Annotate, Video Editor, History, or optional auto-upload after capture to **Cloudup.com**, AWS S3, Cloudflare R2, Google Drive, imgbb, or custom ShareX-style HTTP uploaders.
  - Native **Cloudup.com** support accepts screenshots, GIFs, and recordings up to 200 MB, signs in with your Cloudup account (exchanging credentials once for a Keychain-stored device token) or an OAuth Bearer token, and copies your preferred link style (Share Page, Direct File, or Stream Page).
  - Uploads go directly from your Mac to the selected provider with no relay server.
- **App localization**: Native macOS per-app language support in 10 languages: English, Vietnamese, Simplified Chinese, Traditional Chinese, Spanish, Japanese, Korean, Russian, French, and German.

## Shortcuts

| Action                                                   | Shortcut |
| -------------------------------------------------------- | -------- |
| All-in-One capture (frame first, then pick action)       | `⌥⇧A`    |
| Fullscreen screenshot                                    | `⇧⌘3`    |
| Area screenshot                                          | `⇧⌘4`    |
| ↳ Toggle manual/app window mode (`Application Capture`) | `A`      |
| Repeat last area screenshot                              | `⌃⌘⇧4`   |
| Area screenshot + inline annotate                        | `⇧⌘7`    |
| Active window capture                                    | `⇧⌘9`    |
| Scrolling screenshot                                     | `⇧⌘6`    |
| Screen recording (start/stop toggle)                     | `⇧⌘5`    |
| Pause/Resume recording (optional, recommended `⌘⇧Space`) | _unset_  |
| OCR text capture                                         | `⇧⌘2`    |
| Object cutout capture                                    | `⇧⌘1`    |
| Smart element capture                                    | `⌥⇧4`    |
| Measure screen (screen ruler)                            | `⌥⇧M`    |
| Open Annotate                                            | `⇧⌘A`    |
| Open Video Editor                                        | `⇧⌘E`    |
| Open Cloud Uploads                                       | `⇧⌘L`    |
| Show shortcuts list                                      | `⇧⌘K`    |
| History panel toggle                                     | `⇧⌘H`    |

### Automations

Run a whole capture flow from one shortcut in **Settings → Automations**. Built in: **Quick Copy** (area, image on the clipboard), **Cloud Share** (area, upload, link on the clipboard), **Docs Shot** (window, canvas preset, max 1600 px, WebP, saved to your docs folder, Markdown copied), **GIF Share** (record an area as a GIF, upload, link copied) and **Translate Snip** (area, recognize text, translate, copy). Build your own from a source (screenshot, scrolling capture, recording or GIF, clipboard image, or a file) and any order of steps: canvas preset, resize, convert / optimize, remove metadata, recognize text, translate, convert to GIF, upload, copy link (URL, Markdown, HTML, BBCode or your own template), copy text, save to a folder with a name template, show in Finder, pin, Quick Access, Annotate, notification. The editor marks steps that have nothing to work on (for example Translate before Recognize text). The original capture is never changed, a failed upload still copies the image and offers **Retry** in the notification, and **Activity** lists recent runs with step timings.

Automations can also start from the menu bar, a Quick Access card or History item, `ch93shot://automation/run`, the command line and Apple Shortcuts, and can run on an existing file. Right-click images in Finder and choose **Quick Actions ▸ Run CH93Shot Automation…**, or drop files on the menu bar icon, to pick an automation for them. Steps can branch: **Condition** checks the app you captured, the capture mode, file type or size and stops or skips steps, **Ask** shows a picker at the pointer (number keys pick), **Run Automation** reuses another automation. **Route by App…** in the editor sets up per-app routing, and the built-in **Share Menu** and **Design Router** show both. Turn on **Allow URL scheme, command line and Shortcuts** for an automation first, then for example `ch93shot automation run "Cloud Share"`.

## Quick Access card actions

Hover a Quick Access card, then press the key. Active only while the pointer is over a card.

| Action | Shortcut |
| ------ | -------- |
| Copy | `⌘C` |
| Save / Open | `⌘S` |
| Edit | `⌘E` |
| Upload to cloud | `⌘U` |
| Pin screenshot to screen | `⌘P` |
| Delete | `⌘⌫` |
| Close | `⌘W` |
| Collapse to screen edge | `⌥H` |

## Command line tools

The `ch93shot` helper is at `/Applications/CH93Shot.app/Contents/Helpers/ch93shot`. Add it to your `PATH` from **Settings → Command Line → Install**.

Access is approved per calling app. All commands other than `ch93shot status` require an approved caller app; after approval, that app can use later commands without repeated prompts.

~~~bash
ch93shot list windows --app Safari
ch93shot capture window --app Safari --max-dimension 1568 -o shot.png
ch93shot capture area --rect 0,0,800,600 -o area.png
ch93shot record screen --duration 10 -o demo.mov
ch93shot measure window --app Safari --at 24,180 --box 0,0,800,60
~~~

See the [CLI reference](docs/CLI.md).

## Automation

CH93Shot registers the `ch93shot://` URL scheme so launchers and automation tools (such as the [Raycast Extension](https://www.raycast.com/chkzz/ch93shot), Alfred, or custom scripts) can trigger capture actions. This integration can be toggled on or off under **Settings → Advanced → URL Scheme integration**.

| Action                 | URL                                |
| ---------------------- | ---------------------------------- |
| All-in-One capture     | `ch93shot://capture/all-in-one`      |
| Fullscreen screenshot  | `ch93shot://capture/fullscreen`      |
| Area screenshot        | `ch93shot://capture/area`            |
| Repeat area screenshot | `ch93shot://capture/repeat-area`     |
| Delayed area screenshot | `ch93shot://capture/delayed`         |
| Application window     | `ch93shot://capture/application`     |
| Active window          | `ch93shot://capture/active-window`   |
| Area annotate          | `ch93shot://capture/area-annotate`   |
| Scrolling screenshot   | `ch93shot://capture/scrolling`       |
| OCR text capture       | `ch93shot://capture/ocr`             |
| Smart element capture  | `ch93shot://capture/smart-element`   |
| Object cutout capture  | `ch93shot://capture/object-cutout`   |
| Screen recording       | `ch93shot://record/screen`           |
| Application recording  | `ch93shot://record/application`      |
| Open Annotate          | `ch93shot://open/annotate`            |
| Combine images         | `ch93shot://open/combine`             |
| Open Video Editor      | `ch93shot://open/video-editor`        |
| Open Cloud Uploads     | `ch93shot://open/cloud-uploads`       |
| Open Capture History   | `ch93shot://open/history`             |
| Pick color             | `ch93shot://tools/pick-color`         |
| Measure screen         | `ch93shot://tools/measure`            |
| Show shortcuts list    | `ch93shot://show/shortcuts`           |
| Open Settings          | `ch93shot://settings`                 |
| Open Settings tab      | `ch93shot://settings?tab=annotate`    |

`ch93shot://open/combine` opens the image picker. Automation tools can skip the picker by passing two or more URL-encoded local paths as repeated `file` parameters:

~~~bash
open 'ch93shot://open/combine?file=/tmp/first.png&file=/tmp/second.png'
~~~

See [Shortcuts and URL scheme](docs/SHORTCUTS.md) for details.

## Security and privacy

CH93Shot is not sandboxed and runs with the privileges of the user account that launched it. It uses the macOS Hardened Runtime, Developer ID signing, and Apple notarization; library validation stays enabled so only code signed by CH93Shot or Apple can load. Captures and recordings are stored locally, and users initiate uploads to their own AWS S3, Cloudflare R2, Google Drive, or imgbb account. Built-in OCR uses Apple Vision on-device; if a custom OpenAI-compatible OCR endpoint is configured, OCR requests include the captured image and are sent to that endpoint. CH93Shot collects no telemetry.

Cloud credentials (including the imgbb API key), OAuth tokens, and custom OCR API keys are stored exclusively in the macOS Keychain. The optional cloud-credential protection password is SHA-256 hashed and never stored in plaintext. Cloud credentials can be transferred only through a manual, passphrase-encrypted export/import, and custom OCR API keys are excluded from configuration and credential exports. The portable TOML configuration contains preferences only; it excludes secrets, capture and upload history, caches, CLI approvals, and security-scoped bookmarks. See [SECURITY.md](SECURITY.md) for network-request details and the full security policy, and the [configuration guide](docs/CONFIGURATION.md) for portable settings.

To report a vulnerability, use a [GitHub Security Advisory](https://github.com/coreyhall93/ch93-shot/security/advisories/new) or contact the maintainer privately. See [SECURITY.md](SECURITY.md) for reporting details.

## More details

- [Capture and OCR](docs/CAPTURE.md) · [Scrolling capture](docs/SCROLLING_CAPTURE.md) · [Recording](docs/RECORDING.md)
- [Annotate](docs/ANNOTATE.md) · [Video Editor](docs/VIDEO_EDITOR.md) · [Quick Access](docs/QUICK_ACCESS.md) · [History](docs/HISTORY.md)
- [Cloud Upload](docs/CLOUD.md) · [Shortcuts and URL scheme](docs/SHORTCUTS.md) · [CLI](docs/CLI.md)
- [Configuration and preferences](docs/CONFIGURATION.md) · [Preferences reference](docs/PREFERENCES.md) · [Updates and diagnostics](docs/UPDATES.md)
- [Development](docs/DEVELOPMENT.md) · [Build and packaging](docs/BUILD.md) · [Docs map](docs/README.md)
- [OCR benchmark results and methodology](docs/OCR_BENCHMARK.md)

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## Contributors

Thanks to all the people who contribute to CH93Shot!

<a href="https://github.com/coreyhall93/ch93-shot/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=coreyhall93/ch93-shot" />
</a>

## Featured On

<p>
  <a href="https://www.producthunt.com/products/ch93shot?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-ch93shot" target="_blank" rel="noopener noreferrer"><img alt="CH93Shot - Think CleanShot X, but open-source and developer-friendly | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1097629&amp;theme=light&amp;t=1773585048784"></a>
  <a href="https://unikorn.vn/p/ch93shot?ref=embed-ch93shot" target="_blank"><img src="https://unikorn.vn/api/widgets/badge/ch93shot?theme=light" alt="CH93Shot trên Unikorn.vn" style="width: 250px; height: 54px;" width="250" height="54" /></a>
</p>

## Star History

<a href="https://www.star-history.com/?repos=duongductrong%2FCH93Shot&type=date&logscale=&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/image?repos=coreyhall93/ch93-shot&type=date&theme=dark&logscale&legend=top-left" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/image?repos=coreyhall93/ch93-shot&type=date&logscale&legend=top-left" />
   <img alt="Star History Chart" src="https://api.star-history.com/image?repos=coreyhall93/ch93-shot&type=date&logscale&legend=top-left" />
 </picture>
</a>

## Acknowledgments

CH93Shot is inspired by [CleanShot X](https://cleanshot.com/), an advanced screenshot and screen recording application for macOS.

## License

BSD 3-Clause License. See [LICENSE](LICENSE).
