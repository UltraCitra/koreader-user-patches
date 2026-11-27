# KOReader User Patches

**English** | [한국어](./README.ko.md)

**KOReader User Patches** is a collection of **Lua user patches** built to improve KOReader's usability and optimize resource usage on E-Ink devices.

> [!NOTE]
> **AI-Assisted Development Notice**  
> This project was designed, implemented, tested, and documented in collaboration with generative AI.  
> While it has been tested and optimized on real E-Ink hardware, unexpected behavior may occur depending on your device model, KOReader version, or installed plugins. Backing up your existing settings before applying patches is recommended.

---

## Patch List

| File | Key Features | Notes |
| --- | --- | --- |
| [`2-nodrag.lua`](#1-2-nodraglua) | Disables popup window dragging and minimizes memory allocation | Compatible with all versions |
| [`2-endoc.lua`](#2-2-endoclua) | Simplified 2-button end-of-document dialog, optional page-1 reset, hardware key mapping | All languages, remote/volume key support |
| [`2-comicinfo.lua`](#3-2-comicinfolua) | Automatic CBZ `ComicInfo.xml` metadata parsing and bookmark-to-TOC conversion | KOReader `v2025.08` or later recommended |

---

## Patch Details

### 1. [2-nodrag.lua](./Patches/2-nodrag.lua)
Prevents **unnecessary E-Ink screen flashes and ghosting** caused by slight finger slips accidentally dragging popup windows (dictionary, footnotes, menus, etc.).

- **Safe Structure Preservation**: Preserves essential metatables and internal structure of `MovableContainer` while disabling only drag gesture registration (`init`) and movement handlers.
- **Resource Optimization**: Skips allocating drag-detection gesture objects (`GestureRange`, `Geom`) on popup creation and eliminates touch coordinate hit-testing overhead.
- **Full Compatibility**: Normal interactions inside popups—such as button taps, text scrolling, and document page turns—remain unaffected, and it works without conflicts alongside external plugins like `Project: Title`.

### 2. [2-endoc.lua](./Patches/2-endoc.lua)
Streamlines the dialog shown upon reaching the end of a document, adding **progress reset for re-reading and hardware key controls** for smoother sequential reading.

- **Automatic All-Language Support**: Hooks the end-of-document event directly and uses KOReader's built-in localization (`gettext`), automatically displaying native dialog text and button labels in Korean, English, Japanese, and all other UI languages.
- **Simplified 2-Button Dialog**: Reduces the dialog buttons to **`File browser`** and **`Open next file`**.
- **Auto Reset to Page 1 (ON/OFF Option)**: Automatically resets the current document's reading progress back to **page 1** when returning to the file browser or opening the next file (enabled by default).
- **Last-File Handling**: When pressing `Open next file` on the last file in a folder, skips resetting progress and displays a concise notification instead.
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
Automatically reads `ComicInfo.xml` inside `.cbz` archives at the document engine (`PdfDocument`) layer. Because it does not touch UI menus, it integrates automatically with stock CoverBrowser and `Project: Title` without manual execution.

- **Requirement**: KOReader `v2025.08` or later (uses built-in `ffi/archiver`)
- **Automatic Metadata Mapping**: Automatically extracts the tags below during library scanning and reading.
- **Bookmark → Native Chapter (TOC) Conversion**: Converts `<Page>` entries with a `Bookmark` attribute inside `<Pages>` into KOReader native TOC entries (automatically converts 0-based `Image` indices in `ComicInfo.xml` to 1-based page numbers).
- **Performance Optimization**: Extracts only metadata in a single pass during library scanning, lazily parses the TOC once when the book is actually opened, and frees the raw XML string immediately afterward.

| `ComicInfo.xml` Tag | KOReader Field | Notes |
| --- | --- | --- |
| `<Title>` | Title (`title`) | Keeps default filename if omitted |
| `<Series>` | Series (`series`) | Groups series and populates series badges |
| `<Number>` (fallback: `<Volume>`) | Series index (`series_index`) | Automatically extracts numbers from `"01"`, `"1.5"`, `"1권"`, `"#02"`, `"Vol.3"`, etc. |
| `<Writer>`, `<Penciller>` | Authors (`authors`) | Deduplicated and joined (falls back to `Inker`/`CoverArtist` if omitted) |
| `<Summary>` | Description (`description`) | Shown in book information synopsis |
| `<Genre>`, `<Tags>` | Keywords (`keywords`) | Deduplicated and joined |
| `<LanguageISO>` | Language (`language`) | `ko`, `ja`, `en`, etc. |

> [!IMPORTANT]
> **Post-Installation Note (Cache Refresh)**  
> CBZ files in folders you have already browsed prior to installing this patch may still have empty metadata cached in KOReader's database.  
> After applying the patch, run **Refresh cached book information** in the file browser settings (newly added CBZ files will be recognized automatically).

---

## Installation & Usage

1. Download the desired `.lua` patch file(s) from the `Patches/` folder.
2. Copy them into the `patches/` directory inside your KOReader installation folder, then restart KOReader.

```text
<KOReader directory>/patches/
├── 2-nodrag.lua
├── 2-endoc.lua
└── 2-comicinfo.lua
```

- For platform-specific `patches/` paths and full details, refer to the [KOReader User Guide (User Patches)](https://koreader.rocks/user_guide/#L2-userpatches).

---

## Tested Environment

| Item | Specification / Version |
| --- | --- |
| **Device** | Onyx Boox Go 7 Color Gen II |
| **OS** | Android 13 |
| **KOReader** | `v2026.07.1` |
| **Main Plugin** | Project: Title `v3.8.3` |
| **External Input** | 8BitDo Micro (Keyboard mode) |

---

## Project Structure

```text
koreader-user-patches/
├── Patches/
│   ├── 2-nodrag.lua      # Disable popup dragging & optimize memory usage
│   ├── 2-endoc.lua       # Simplified 2-button end-of-doc dialog, page-1 reset & key mapping
│   └── 2-comicinfo.lua   # Automatic CBZ ComicInfo.xml metadata & bookmark-to-TOC integration
├── img/
│   ├── endoc_original.png
│   └── endoc_patched.png
├── LICENSE               # MIT License
├── README.md             # English README
└── README.ko.md          # Korean README
```

---

## License

This project is distributed under the **MIT License**. See [LICENSE](./LICENSE) for details.
