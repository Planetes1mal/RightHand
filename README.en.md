# RightHand · 右手

[简体中文](README.md) | English

RightHand is a native macOS utility that adds actions to the Finder right-click menu: copy a path, open the folder in a terminal or an editor, create a file, and move or copy items to the folders you use most. You decide what goes in the menu and in what order.

RightHand does not use the network and collects no data. All settings stay on your Mac.

<p align="center">
  <img src="screenshots/settings.en.png" width="820" alt="The Menu pane of the settings window">
</p>
<p align="center">
  <img src="screenshots/finder-menu.en.png" width="250" alt="RightHand items in the Finder right-click menu">
</p>

## Features

- **Copy Path**: full path, path starting with `~`, name, name without extension, path of the enclosing folder, shell-quoted path, file URL, and relative path (from the Git repository root or from a folder you choose). You can also define your own formats with a template, for example a Markdown link.
- **Open**: open in a terminal, or open with an editor. Both can be set to another app that you have installed.
- **New**: folder, Markdown file, Word document.
- **Move to, Copy to**: move or copy the selection to your favorite folders and to recently used folders. A move can be undone.
- **Custom menu**: reorder items, turn single items on or off, make groups, change icons. Files, folders, multiple items and empty space can each have their own menu. The settings window shows a live preview.
- **Shortcuts**: press `⌃⌥R` in Finder to open the RightHand menu at the pointer. Each copy format can also have its own shortcut.
- **Language**: Simplified Chinese and English. Follow the system, or pin one.

## Requirements

- macOS 27 or later
- To build from source: Xcode 27 and an Apple ID (a free account is enough; it is used for signing)

## Build and install

There is no prebuilt download yet. Build it yourself:

1. Set the Team ID used for signing:

   ```sh
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```

   Open `Config/Local.xcconfig` and set `DEVELOPMENT_TEAM` to your Team ID. The file explains how to find it.

2. Build, then install to `~/Applications`:

   ```sh
   scripts/build.sh
   scripts/install.sh
   ```

3. Open `~/Applications/RightHand.app`. The first time, it opens on the Advanced pane. Do the two things it asks for:
   - Enable the Finder extension in System Settings.
   - Enable the background service.

4. To use shortcuts, also grant two permissions: Accessibility (to listen for the shortcut) and Automation for Finder (to read the selection). The Advanced pane has a button for each.

Build with the scripts, not with Run in Xcode. When two copies of the extension are registered, Finder can load the old one, and the menu shows duplicate or stale items.

To uninstall:

```sh
scripts/uninstall.sh
```

## Project layout

| Path | What it holds |
|---|---|
| `App/` | The settings app |
| `FinderExtension/` | The Finder extension. It builds the menu and forwards clicks. |
| `Agent/` | The background service. It performs every action and provides the menu bar icon and the shortcuts. |
| `Packages/RightHandKit/` | Code shared by the three, and the unit tests |
| `Config/` | Build settings: bundle IDs, App Group, version |
| `scripts/` | Build, install, uninstall and log scripts |

The Finder extension runs in a sandbox and cannot write files, so every action goes to the background service over XPC.

## Development

```sh
swift test --package-path Packages/RightHandKit   # unit tests
scripts/build.sh                                  # build
swift scripts/check-localization.swift            # after a build: check that every interface string has English
scripts/logs.sh                                   # live logs of the three processes
```

Interface text is written in Chinese in the source. The Chinese text is also the localization key, and the English translations are in the `Localizable.xcstrings` of each target.

If you fork the project, set `RH_BUNDLE_ID_PREFIX` to your own prefix in `Config/Local.xcconfig`, so that your bundle IDs do not clash with the original.

## License

[MIT](LICENSE)
