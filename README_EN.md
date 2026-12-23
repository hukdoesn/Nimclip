<div align="center">
  <img src="./Cliplet/Assets.xcassets/NimclipAppIcon.imageset/nimclip-app-icon.png" width="112" height="112" alt="Nimclip icon">
  <h1>Nimclip</h1>
  <p>Clipboard history &amp; native translation manager for macOS</p>
  <p><a href="./README.md">简体中文</a> · <strong>English</strong></p>
  <p>
    <img src="https://img.shields.io/badge/macOS-15.0%2B-242424?style=flat-square&logo=apple&logoColor=white" alt="macOS 15.0+">
    <img src="https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-supported-554f49?style=flat-square" alt="Apple Silicon and Intel">
    <img src="https://img.shields.io/badge/License-Apache--2.0-71685f?style=flat-square" alt="Apache License 2.0">
    <img src="https://img.shields.io/github/downloads/hukdoesn/Nimclip/total?style=flat-square&label=Release%20Downloads&color=5f6f65" alt="Total GitHub Releases downloads">
  </p>
</div>

<p align="center">
  <img src="./docs/images/nimclip-macbook-themes.png" width="1120" alt="Nimclip in light and dark themes">
</p>

## What is Nimclip?

Nimclip is a free, open-source, native, local-first clipboard history and translation tool for macOS. Built with Swift, SwiftUI, and SwiftData, it lives in the menu bar. Press <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>V</kbd> to find, organize, and paste previous clips, or use global shortcuts and context menus for on-device selection, screenshot, and input translation.

## Features

- History for text, links, code, images, and rich text, including source app names and icons
- Automatic classification of links and common code, with filters for all content, text, links, code, and images
- Search across text, recognized image text, source app names, and tags
- Favorites plus create, rename, delete, color-code, and filter by tags
- Preservation of rich-text formatting and images, with optional plain-text copy and paste
- Ordered multi-item text collection for a single copy or paste
- Batch deletion of text and images, with select-all for current results and confirmation of clip and favorite counts
- Image thumbnails, full image previews, and scrollable long-text previews
- Repeated copies refresh the existing item and move it to the top instead of creating duplicates
- Native on-device translation powered by macOS 15+ Apple Translation and Vision OCR: selection translate (<kbd>⌥</kbd> <kbd>D</kbd>), screenshot translate (<kbd>⌥</kbd> <kbd>S</kbd>), input translate (<kbd>⌥</kbd> <kbd>A</kbd>), and right-click translation for any text or image clip in history
- Floating translation window with automatic language detection, primary/secondary language auto-switching, smart OCR line-break merging, language swap, window pinning, and one-click copy
- Customizable global shortcuts, history limit, retention period, and launch at login; the oldest non-favorites are deleted automatically at the limit, while favorites do not count toward it
- Pause and resume clipboard recording
- Independent light and dark appearances
- Instant in-app switching between Simplified Chinese and English
- Automatic GitHub Releases update checks after launch and while the app is running

## Quick start

| Action | How |
| --- | --- |
| Open history | Click the menu bar icon or press <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>V</kbd> |
| Selection translate | Select text in any app and press <kbd>⌥</kbd> <kbd>D</kbd> |
| Screenshot translate | Press <kbd>⌥</kbd> <kbd>S</kbd> and drag over any screen region for OCR + translation |
| Input translate | Press <kbd>⌥</kbd> <kbd>A</kbd> to open the floating translation panel, type or paste, then press <kbd>Return</kbd> |
| Translate a clip | Right-click any text or image clip in history and click **Translate** |
| Search | Start typing after opening; the search field is focused automatically |
| Select an item | Use <kbd>↑</kbd>/<kbd>↓</kbd> to move through the results |
| Paste | Click an item, or select it and press <kbd>Return</kbd> |
| Preview | Hover over an item and hold <kbd>⌥ Option</kbd> |
| More actions | Right-click an item to copy, paste as plain text, translate, favorite, tag, open a link, or delete |
| Delete an item | Select it and press <kbd>Delete</kbd>, or use the context menu |
| Delete multiple items | Click “Select” at the top, check clips or select all current results, then click “Delete Selected” and confirm; the context menu also offers this mode |
| Combine items | Enter multi-item mode, select text items in order, then copy or paste |
| Close the panel | Press <kbd>Esc</kbd> or click outside (pinned translation panels stay on top) |

Every time the panel opens, Nimclip selects the first item in the current search and filter results and scrolls the list to the top, keeping the newest available content ready to use.

In selection mode, clicking a clip toggles its checkmark. Changing search or filters, canceling selection, or closing the panel clears the selection. Select All does not include clips copied afterward. Explicitly selected favorites can also be deleted; the confirmation shows their count.

Default and customized global shortcut keys are order-independent. With the default <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>V</kbd> shortcut, Nimclip opens as soon as all three keys are held, whether V or the modifiers were pressed first. A held chord triggers only once until one of its required keys is released.

## Interface

### Image and long-text previews

Images appear as thumbnails in clipboard history and can be opened in a full preview. Long text also supports a separate, scrollable preview.

<p align="center">
  <img src="./docs/images/nimclip-image-preview-real.png" width="780" alt="Nimclip image preview">
</p>

### Image text recognition

Image text recognition is enabled by default. Once enabled, newly copied images are indexed automatically with macOS Vision OCR, allowing you to find an image by searching for text inside it. Automatic recognition does not retroactively process images saved before the feature was installed, preventing a surprise burst of CPU work after an upgrade. Those existing images need only one manual indexing pass.

- Automatically detects languages, with Simplified Chinese and English configured as primary recognition languages
- Can be disabled under Settings → Image Text Recognition
- Existing history images can be indexed once in a batch, with progress and cancellation controls
- OCR only creates a search index and does not modify the stored original image
- Recognition runs locally in a low-priority serial queue, uploads nothing, and stops using CPU when finished

### Native Translation (Selection, Screenshot & Input)

Nimclip includes on-device translation built directly on macOS 15+ Apple Translation (`Translation` framework) and Vision OCR—with no third-party API keys or external automation workflows required:

- **Selection Translate (<kbd>⌥</kbd> <kbd>D</kbd>)**: Reads selected text directly via macOS Accessibility first, falling back to a clipboard-preserving capture that restores your pasteboard without polluting clipboard history
- **Screenshot Translate (<kbd>⌥</kbd> <kbd>S</kbd>)**: Launches macOS interactive screen capture (saving only to a temporary file deleted immediately after OCR), recognizes multilingual text, merges wrapped lines cleanly, and translates automatically
- **Input Translate (<kbd>⌥</kbd> <kbd>A</kbd>)**: Opens the floating translation panel anytime; type or paste text and press <kbd>Return</kbd> to translate (use <kbd>⇧</kbd> <kbd>Return</kbd> for a newline)
- **Clipboard History Integration**: Right-click any text or image clip in history and choose **Translate**, or use the translate menu in the top toolbar
- **Smart Auto-Direction & Offline Packs**: Detects source language automatically and switches between your primary and secondary languages (Simplified Chinese ⇄ US English by default); macOS prompts to download official offline language packs on first use

<p align="center">
  <img src="./docs/images/nimclip-translation-themes-en.png" width="1120" alt="Nimclip screenshot translation in light and dark themes, showing automatic language detection, merged OCR lines, window pinning, and Copy Translation">
</p>
<p align="center"><sub>Floating translation panel: automatic language detection, merged OCR lines, and one-click copy (example content)</sub></p>

<p align="center">
  <img src="./docs/images/nimclip-translation-settings-themes-en.png" width="1120" alt="Nimclip translation settings: shortcuts in the light window and preferred languages, OCR line merging, the on-device engine, and permissions in the dark window">
</p>
<p align="center"><sub>Translation settings: shortcuts (light), preferred languages, the on-device engine, and permissions (dark)</sub></p>

### Settings

Configure the app language, appearance, global shortcuts, history limit, retention period, image text recognition, translation preferences, launch at login, and macOS permissions across the General and Translation panes.

<p align="center">
  <img src="./docs/images/nimclip-settings-appearance-history.png" width="1120" alt="Nimclip appearance, shortcut, and history settings in light and dark themes">
</p>
<p align="center"><sub>Appearance, shortcut, and history settings</sub></p>

<p align="center">
  <img src="./docs/images/nimclip-settings-ocr-general.png" width="1120" alt="Nimclip image text recognition, general, and direct-paste settings">
</p>
<p align="center"><sub>Image text recognition, general, and direct-paste settings</sub></p>

Defaults:

| Setting | Default | Range |
| --- | --- | --- |
| Show history shortcut | <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>V</kbd> | Record a different shortcut in the app |
| Selection translate shortcut | <kbd>⌥</kbd> <kbd>D</kbd> | Customize or reset under Settings → Translate |
| Screenshot translate shortcut | <kbd>⌥</kbd> <kbd>S</kbd> | Customize or reset under Settings → Translate |
| Input translate shortcut | <kbd>⌥</kbd> <kbd>A</kbd> | Customize or reset under Settings → Translate |
| Auto language pair | Simplified Chinese ⇄ English (US) | Configurable primary & secondary languages |
| Merge screenshot line breaks | Enabled | Toggle in Settings or inside the translation panel |
| History limit | 500 items | 100–5000 items |
| Retention period | 2 days | 1–365 days |
| Image text recognition | Enabled | Can be disabled; existing images can be indexed manually |
| Launch at login | Disabled | Can be enabled in Settings |
| Automatic update reminders | Enabled | Can be disabled; manual checks remain available from About |

The history limit applies only to non-favorite clips. When it is exceeded, Nimclip automatically removes the oldest non-favorites and their local image files. Favorites are never removed automatically, so the total item count can exceed the configured limit.

### Update notifications

By default, Nimclip checks GitHub Releases about four seconds after launch and then every 10 minutes while running. Only a newer stable release is offered, and failed automatic checks do not interrupt your work. You can disable automatic update reminders under Settings → General; doing so stops background checks while manual checks remain available from the About page.

When an update is available, Nimclip can open its Release page. Automatic reminders for the same version are separated by at least 24 hours. Replacing the app with a newer version does not remove clipboard history stored on your Mac.

<p align="center">
  <img src="./docs/images/nimclip-update-notification.png" width="1120" alt="Nimclip update notification">
</p>

### About

The About page includes the version, open-source license, project home, contact options, and a Support entry. Support displays the WeChat Pay and Alipay QR codes inside Nimclip.

## Privacy and storage

Nimclip persists clipboard history locally with SwiftData and SQLite. Your history remains available after quitting the app or restarting your Mac.

- Clipboard contents stay on your Mac
- No account is required
- Clipboard contents are never uploaded
- Image text recognition uses macOS Vision OCR; its working image is scaled to at most 2560 pixels on the longest side without changing the original
- Translation runs locally through Apple's native `Translation` framework and on-device language packs with no third-party API keys; temporary capture files are deleted immediately after OCR
- The default retention policy is 500 items for 2 days
- Favorites are never removed automatically
- Clear History preserves favorites; deleting an individual item also removes its local image files
- History and settings: `~/Library/Application Support/Cliplet.store`
- Images: `~/Library/Application Support/Cliplet/ClipboardImages/`

Automatic update checks request only public release metadata from GitHub and never include clipboard contents.

## Support

Nimclip is free and open source, and every feature remains free to use. If it helps you, you can optionally buy the author a coffee.

<table align="center">
  <tr>
    <th>WeChat Pay</th>
    <th>Alipay</th>
  </tr>
  <tr>
    <td align="center"><img src="./docs/images/nimclip-wechat-pay.png" width="260" alt="WeChat Pay QR code"></td>
    <td align="center"><img src="./docs/images/nimclip-alipay.png" width="260" alt="Alipay QR code"></td>
  </tr>
</table>

## Installation

Download the appropriate archive from [GitHub Releases](https://github.com/hukdoesn/Nimclip/releases):

- Apple Silicon: `Nimclip-macOS-arm64.zip`
- Intel: `Nimclip-macOS-x86_64.zip`

1. Unzip the archive and move `Nimclip.app` into the Applications folder.
2. Open Nimclip.
3. Press <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>V</kbd> to open clipboard history.

Nimclip requires macOS 15.0 or later. Direct paste requires macOS Accessibility permission. Without it, Nimclip can still copy the selected item so you can paste it manually.

Both Apple Silicon and Intel archives are provided. The download badge at the top counts total asset downloads across GitHub Releases.

### First launch

If macOS prevents Nimclip from opening:

1. Double-click `Nimclip.app` once, then close the system warning.
2. Open System Settings → Privacy & Security.
3. Find Nimclip in the Security section and click **Open Anyway**.
4. Enter your Mac login password and confirm.

If it is still blocked, verify that the archive came from the Nimclip repository, then run:

```bash
xattr -dr com.apple.quarantine "/Applications/Nimclip.app"
open "/Applications/Nimclip.app"
```

### Permissions

- **Accessibility (Direct Paste & Selection Translate)**: Open Nimclip Settings → General or Translate, click **System Settings**, and enable Nimclip under Privacy & Security → Accessibility. Without it, history, search, copy, OCR, input translation, and previews still work; paste falls back to copy-only.
- **Screen Recording (Screenshot Translate)**: Allow Nimclip under Privacy & Security → Screen Recording when prompted, or open it directly from Settings → Translate.
- **Offline Translation Languages**: macOS prompts to download the required on-device language pack the first time you translate a language pair, and you can manage packs anytime via Settings → Translate → Languages.

## Build from source

Requirements:

- macOS 15.0 or later
- Xcode 16 or later
- Swift 6

Open `Cliplet.xcodeproj` in Xcode, or run the following commands from the repository root:

```bash
xcodebuild build \
  -project Cliplet.xcodeproj \
  -scheme Cliplet \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO

xcodebuild test \
  -project Cliplet.xcodeproj \
  -scheme Cliplet \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO
```

Create ad-hoc signed distributable archives:

```bash
./package.sh arm64
./package.sh x86_64
```

Artifacts are written to `dist/`, together with a SHA-256 checksum for each ZIP. A self-built app without Apple Developer ID signing and notarization may still require the first-launch Gatekeeper steps above.

## Community

- [LINUX DO — A new kind of ideal community](https://linux.do/)

## License

Nimclip is open source under the [Apache License 2.0](./LICENSE). Modified or redistributed versions must retain `LICENSE`, `NOTICE`, the original project attribution, and a notice describing the changes.

Project home: <https://github.com/hukdoesn/Nimclip>

<div align="center">
  <sub>© 2026 hukdoesn ｜ 胡图图不涂涂</sub>
</div>
