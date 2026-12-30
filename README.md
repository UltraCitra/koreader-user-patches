# KOReader User Patches

**English** | [한국어](./README.ko.md)

**KOReader User Patches** is a collection of **Lua user patches** built to improve KOReader's usability on E-Ink devices.

> [!NOTE]
> Behavior may vary depending on your device model, KOReader version, or installed plugins. Backing up your existing settings before applying patches is recommended.

---

## Patch List

| File | Key Features | Notes |
| --- | --- | --- |
| [`2-nodrag.lua`](#1-2-nodraglua) | Disables popup window dragging | Compatible with all versions |
| [`2-endoc.lua`](#2-2-endoclua) | Simplified 2-button end-of-document dialog, optional page-1 reset, hardware key mapping | All languages, remote/volume key support |
| [`2-comicinfo.lua`](#3-2-comicinfolua) | Automatic CBZ `ComicInfo.xml` metadata and bookmark-to-TOC support | KOReader `v2025.08` or later |
| [`2-panelsave.lua`](#4-2-panelsavelua) | Saves the cropped comic panel from Panel Zoom as a lossless PNG | All languages |

---

## Patch Details

### 1. [2-nodrag.lua](./Patches/2-nodrag.lua)
Prevents **unnecessary E-Ink screen flashes and ghosting** caused by slight finger slips accidentally dragging popup windows (dictionary, footnotes, menus, etc.).

- **Drag-Only Block**: Cleanly disables popup dragging without affecting button taps, text scrolling, or document page turns.
- **Plugin Compatibility**: Works smoothly alongside external plugins such as `Project: Title`.

### 2. [2-endoc.lua](./Patches/2-endoc.lua)
Streamlines the dialog shown upon reaching the end of a document, adding **progress reset for re-reading and hardware key controls** for smoother sequential reading.

- **Automatic Language Support**: Automatically follows KOReader's current UI language.
- **Simplified 2-Button Dialog**: Reduces the dialog buttons to **`File browser`** and **`Open next file`**.
- **Auto Reset to Page 1 (ON/OFF Option)**: Automatically resets the current document's reading progress back to **page 1** when returning to the file browser or opening the next file (enabled by default).
- **Last-File Handling**: When pressing `Open next file` on the last file in a folder, skips resetting progress and shows a brief notification instead.
- **Hardware Key & Remote Control**: Supports device volume buttons and Bluetooth remotes (page turners) to select dialog actions directly.

| Stock | Patched |
| --- | --- |
| ![original](./img/endoc_original.png) | ![patched](./img/endoc_patched.png) |

| Action | Mapped Keys |
| --- | --- |
| **File browser (+ reset to page 1)** | `VolumeUp`, `Left`, `Up`, `PageUp`, previous-page key group (`PgBack`) |
| **Open next file (+ reset to page 1)** | `VolumeDown`, `Right`, `Down`, `PageDown`, next-page key group (`PgFwd`) |

> [!TIP]
> **Customization (`TEXT` / `KEYS` / `OPTIONS`)**  
> You can easily customize labels, key bindings, and behavior in the configuration block at the top of the file:
> - **`TEXT`**: Override dialog title (`dialog_title`), button labels (`btn_file_manager`, `btn_next_file`), and last-file notice (`msg_last_file`) — leave as `nil` to automatically use KOReader's current UI language.
> - **`KEYS`**: Edit the list of KOReader key names mapped to `file_manager` and `next_file` (set to `{}` to disable).
> - **`OPTIONS.reset_to_first_page`**: `true` resets progress to page 1 / `false` keeps progress at the last page.

### 3. [2-comicinfo.lua](./Patches/2-comicinfo.lua)
Automatically loads `ComicInfo.xml` metadata and bookmarks from `.cbz` archives.

- **Requirement**: KOReader `v2025.08` or later
- **Seamless Integration**: Works automatically with stock CoverBrowser and `Project: Title` with no manual steps, while keeping library scanning fast.
- **Supported Metadata**: Supports title, series and volume/issue index, authors, description, genres/tags, language, and bookmarks (converted to native chapters/TOC).

<details>
<summary><strong>Detailed Metadata Mapping</strong></summary>

| `ComicInfo.xml` Tag | KOReader Field | Notes |
| --- | --- | --- |
| `<Title>` | Title (`title`) | Keeps default filename if omitted |
| `<Series>` | Series (`series`) | Groups series and populates series badges |
| `<Number>` (fallback: `<Volume>`) | Series index (`series_index`) | Automatically extracts numbers from `"01"`, `"1.5"`, `"1권"`, `"#02"`, `"Vol.3"`, etc. |
| `<Writer>`, `<Penciller>` | Authors (`authors`) | Deduplicated and joined (falls back to `Inker`/`CoverArtist` if omitted) |
| `<Summary>` | Description (`description`) | Shown in book information synopsis |
| `<Genre>`, `<Tags>` | Keywords (`keywords`) | Deduplicated and joined |
| `<LanguageISO>` | Language (`language`) | `ko`, `ja`, `en`, etc. |

</details>

> [!IMPORTANT]
> **Post-Installation Note (Cache Refresh)**  
> CBZ files in folders you have already browsed prior to installing this patch may still have empty metadata cached in KOReader's database.  
> After applying the patch, run **Refresh cached book information** in the file browser settings (newly added CBZ files will be recognized automatically).

### 4. [2-panelsave.lua](./Patches/2-panelsave.lua)
Adds a **`Save`** button to the comic **Panel Zoom** viewer (triggered by long-pressing a panel) to export only the cropped panel as a clean lossless PNG image.

> [!TIP]
> **Customization (`OPTIONS` / `TEXT`)**  
> You can adjust save behavior in the configuration block at the top of the file:
> - **`OPTIONS.save_dir` / `subfolder`**: Set a custom save folder or subfolder (`nil` uses KOReader's default screenshot directory).
> - **`OPTIONS.png_compression`**: `"default"` (default, fastest), `"high"` (lossless high compression), or `"max"` (smallest size, slower).
> - **`OPTIONS.close_after_save` / `show_buttons_on_open` / `all_image_viewer`**: Toggle auto-close after saving (on by default), showing buttons immediately on open, or enabling the Save button in regular image viewers as well.
> - **`TEXT.btn_save` / `msg_saving`**: Override the Save button label or saving notice (`nil` uses KOReader's UI language automatically).

---

## Installation & Usage

1. Download the desired `.lua` patch file(s) from the `Patches/` folder.
2. Copy them into the `patches/` directory inside your KOReader installation folder, then restart KOReader.

```text
<KOReader directory>/patches/
├── 2-nodrag.lua
├── 2-endoc.lua
├── 2-comicinfo.lua
└── 2-panelsave.lua
```

- For platform-specific `patches/` paths and full details, refer to the [KOReader User Guide (User Patches)](https://koreader.rocks/user_guide/#L2-userpatches).

---

## Tested Environment

Onyx Boox Go 7 Color Gen II (Android 13) · KOReader `v2026.07.1` · Project: Title `v3.8.3` · 8BitDo Micro (Keyboard mode)

---

## License

This project is distributed under the **MIT License**. See [LICENSE](./LICENSE) for details.  
Designed, implemented, and documented in collaboration with generative AI.
