# RightHand · 右手

[简体中文](README.md) | English

RightHand adds commands to the Finder context menu on macOS. Right-click a file to copy its path, open it in an editor, or move it to a favorite folder. Right-click an empty area in a folder to create a document or open a terminal there.

RightHand 0.3.0 can apply view settings when you open a folder. For example, group files by name and sort each group by kind. In Downloads, you can use date added instead.

<p align="center">
  <img src="screenshots/0.3.0/settings.en.png" width="820" alt="Finder Enhancements set to open folders in icon view, group by name, and sort by kind">
</p>
<p align="center">
  <img src="screenshots/0.3.0/finder-menu.en.png" width="253" alt="Finder context menu with Copy Path, Open in Terminal, Open with VS Code, Move to, and Copy to">
</p>

## Finder Enhancements

In RightHand settings, select **Finder Enhancements** in the sidebar. Each option is off by default.

### Choose how folders open

Turn on **Apply Folder Views Automatically**. Choose **View**, **Sort by**, and **Group by** on the same page. RightHand saves each choice as you make it.

| Goal | View | Sort by | Group by |
| --- | --- | --- | --- |
| Group by name and sort each group by kind | Keep current view | Kind | Name |
| Change only the sort order | Keep current view | Date modified | Keep current grouping |
| Show Downloads as a list without groups | List | Date added | None |

To use the last row for Downloads alone, click **Settings…** next to **Folder-specific settings**. Click **Add Folder…** and select Downloads. Choose **List**, **Date added**, and **None**. Turn off **Include Subfolders** and click **Save**.

**Keep current grouping** preserves the folder's groups. **None** turns grouping off. If the folder opens in Gallery view, RightHand keeps that view and applies only the sort order.

You can change the order in Finder while you work. RightHand reapplies your choices when you leave the folder and return. If you turn off automatic views, Finder keeps the last arrangement.

### Find folders, move files, and arrange windows

| Option | How to use it |
| --- | --- |
| Quick Go | Click **Open…** and type a folder name or path. Search favorites, open locations, and recent folders. Switch to an open window or open the folder in a new tab. |
| Reopen Last Closed Folder | Click **Reopen** to return to the folder you just closed. |
| Cut and Paste | Select files or folders in Finder and press `⌘X`. Open the destination folder and press `⌘V` to move the selection. |
| Apply Layout to New Windows | Resize and position a Finder window, then click **Record Current Window**. RightHand uses that size and position for new windows. |

RightHand stores settings and history on your Mac. It sends no usage data. **Quick Go** records the last 30 folders you visited. **Reopen Last Closed Folder** records the last 30 folders you closed. Each option records folders only while enabled. **Move & Copy** keeps a separate history of destinations.

## Finder commands and shortcuts

- **Copy Path** supports full paths, paths starting with `~`, filenames with or without extensions, parent folders, shell-quoted paths, file URLs, and relative paths. Relative paths start at the Git repository root or a folder you choose. Use a custom template to copy a Markdown link.
- Choose a terminal and an editor in **Open With**. You can also create folders, Markdown files, and Word documents in Finder.
- **Move to…** and **Copy to…** list favorites and recent destinations. To undo a move, click **Undo** in the confirmation.
- In **Menu**, reorder commands, hide items, create groups, or change icons. You can customize the menus for files, folders, multiple items, and empty space. The preview shows your changes.
- With Finder active, press `⌃⌥R` to open the RightHand menu at the pointer. You can also assign a shortcut to each path format.

## Build and install from source

You need macOS 27 or later, Xcode 27, and an Apple Account for signing. A free account works. Run the commands from the repository root.

1. Copy the signing configuration before your first build.

   ```sh
   cp -n Config/Local.xcconfig.example Config/Local.xcconfig
   ```

   Set `DEVELOPMENT_TEAM` in `Config/Local.xcconfig` to your Team ID. If you maintain a fork, set `RH_BUNDLE_ID_PREFIX` in the same file to your own prefix to avoid bundle ID conflicts.

2. Build and install RightHand in `~/Applications`.

   ```sh
   scripts/build.sh
   scripts/install.sh
   ```

   The build script unregisters the build copy. Running the app directly from Xcode can leave two extensions registered. Finder may then show duplicate or outdated commands.

3. Open `~/Applications/RightHand.app` and choose **Advanced**. Click **Extension Settings…** and enable the Finder extension in System Settings. Back in RightHand, enable **Background service**. Click **Test Connection** and check that the status reads **Connected**.

4. Grant **Accessibility** access for shortcuts and Finder Enhancements. Enable **Finder automation** to use keyboard shortcuts or cut files. RightHand also uses this permission to read the current folder when the path bar is hidden.

In **Advanced**, choose Simplified Chinese, English, or the system language.

To uninstall RightHand, run `scripts/uninstall.sh` from the repository root.

## Development

| Directory | Contents |
| --- | --- |
| `App/` | Settings window and command-line diagnostics |
| `FinderExtension/` | Sandboxed extension that builds Finder menus and forwards actions over XPC |
| `Agent/` | Background service that runs commands, handles shortcuts, and manages Finder windows |
| `Packages/RightHandKit/` | Shared configuration, menu logic, and unit tests |
| `Config/` | Bundle IDs, App Group, and version number |
| `scripts/` | Build, installation, removal, and logging scripts |

Run the unit tests, then build the app and check its English translations.

```sh
swift test --package-path Packages/RightHandKit
scripts/build.sh
swift scripts/check-localization.swift
```

RightHand uses the Chinese interface text as the localization key. Add English translations to each target's `Localizable.xcstrings`. Run `scripts/logs.sh` to stream logs from all three processes.

## License

[MIT](LICENSE)
