# Midnight Glass Dark Theme Suite for Bazzite & KDE Plasma 6

A modern Dark Mode Global Theme Suite built for **Bazzite** and modern **KDE Plasma 6 (Wayland)** desktops, using neutral black/dark-gray surfaces paired with dynamic user-selected accent colors.

## Environment & Cross-Distro Compatibility

- **Supported Systems:** Works across **KDE Plasma 6.2+ / Qt 6.7+ (Wayland)** distributions, including **Bazzite / Aurora / Nobara**, **Fedora KDE**, **Arch / CachyOS / EndeavourOS / Manjaro**, **Kubuntu 26.04 LTS+ / KDE neon / Debian 13 Trixie+ / Tuxedo OS**, **openSUSE Tumbleweed / Kalpa**, and **NixOS**. (Tested primarily on Bazzite with KDE Plasma 6.8, Qt 6.11, Wayland.)
- **100% User-Space Installation:** Writes strictly to `~/.local/share` and `~/.config`. Makes **zero** `/usr` writes, **zero** `rpm-ostree` package layerings, and survives immutable OS image updates.
- **Minimal Dependencies:** Requires only **Kvantum** (package `kvantum` on Fedora/Arch, `kvantum-qt6` on openSUSE, `qt6-style-kvantum` on Debian/Ubuntu, `kdePackages.qtstyleplugin-kvantum` on NixOS), **Python 3** (stdlib only), and stock **KDE Plasma 6 / KWin** with its **Aurorae** decoration engine (a separate package since Plasma 6.4 that most distros install with Plasma: `aurorae` on Fedora/Arch/NixOS, `aurorae6` on openSUSE, `kwin-style-aurorae` on Debian/Ubuntu). No compiled C++ decoration plugins, external blur forks, or background daemons.
- **Missing Dependencies Are Never Installed for You:** The installer never installs or layers packages (no `rpm-ostree`/`transactional-update`). If Kvantum or Aurorae is missing it prints the package name and falls back to the Breeze style or Breeze window frame for that part, so on immutable systems you can decide yourself whether to add them.

---

## Key Features

- **Neutral Dark Surfaces + Dynamic User Accent:** Base UI surfaces use calm, layered dark grays (`#202020` window/titlebar, `#191919` content view, `#2a2a2a` controls, `#242424` menus), while automatically deriving highlights, active controls, folder icons, and the Start button gradient from your chosen KDE accent color.
- **Two Taskbar Layouts:**
  - **Full-Width Taskbar (Default):** Edge-to-edge centered taskbar (`dodgewindows` auto-hide, group-by-program, click-active-to-minimize, middle-click new instance).
  - **Minimal Floating Taskbar (`--minimal`):** Centered, non-stretched, auto-sizing floating single-island taskbar.
- **Two Blur / Transparency Modes (Live Toggle):**
  - **Classic Frosted Dark (Default):** Dense `#242424` / `#1a1a1a` matte-frosted charcoal with subtle KWin blur grain.
  - **Clear Frosted Glass (Optional):** High-transparency frosted glass for both the taskbar and Start Menu, toggleable live from the Start Menu's settings.
- **Floating Start Menu (`com.win12.startmenu`):**
  - Centered floating popup with `Meta` (Super) key activation (`Alt+F1` binding) and instant type-anywhere search auto-focus.
  - **Customizable Pinned Grid:** Drag-and-drop to reorder pins, right-click any app across *Pinned*, *Recommended*, *All apps*, or *Search* to **Pin/Unpin from Start** or **Pin to Taskbar**, or drag `.desktop` launchers onto the grid.
  - **Verified Default Pins:** Automatically detects your system's default browser along with Dolphin, Konsole, and Bazaar — verifying each application exists before pinning.
  - Full-bleed bottom footer with user avatar, System Settings shortcut, and Power/Session menu.
- **Configurable Taskbar Search (`com.win12.searchpill`):** Defaults to a compact glassmorphic Search icon matching Task View; right-click → **Configure…** to switch between **Search icon only** and **Search box**. Clicking it opens the Start Menu in search mode: just the search box at first, growing to show results as you type. Without a Midnight Glass Start Menu on the same panel, it opens its own search popup.
- **Pure-QML KWin Window Decoration:** Uniform `1px` specular borders on all four sides, `12px` rounded top corners that square off automatically when maximized or tiled, unclipped drop shadows, and full-height draggable titlebars.
- **Pro-Inspector Dolphin & Clean Portal Dialogs:** Scoped solid dark-gray Dolphin layout (wide `8px` rounded breadcrumb bar, flat list canvas, decluttered `F11` right-hand Inspector/Preview pane, full-width status bar with zoom slider, minimal hairline tab close icons) plus opaque dark-gray `xdg-desktop-portal-kde` Open/Save dialogs.

---

## Installation

```bash
chmod +x scripts/install.sh scripts/uninstall.sh scripts/sync-colors.py

# Install and apply immediately (Full-Width Taskbar default; preserves your wallpaper & existing taskbar pins,
# replaces your current panels — uninstall.sh puts them back)
./scripts/install.sh --apply

# Or install and apply with the centered Minimal Floating Taskbar
./scripts/install.sh --apply --minimal
```

### Installer Options

| Flag | Description |
| :--- | :--- |
| `--apply` | Immediately apply the Global Theme, KWin blur/decoration, Dolphin layout, and taskbar template |
| `--minimal` | Use the centered, non-stretched floating single-island taskbar (`com.win12.layout.minimal`) |
| `--accent "#RRGGBB"` | Derive the accent palette from a specific hex color instead of reading `~/.config/kdeglobals` |
| `--no-gtk` | Skip optional user-space `~/.config/gtk-3.0/gtk.css` and `gtk-4.0/gtk.css` styling |
| `--no-dolphin` | Skip optional user-space Dolphin toolbar, QSS, and view defaults |

If a full Plasma shell reload is ever needed after upgrading applets on Bazzite, use systemd rather than `kquitapp6`:

```bash
systemctl --user restart plasma-plasmashell.service
```

---

## Updating Your Accent Color

When you change your accent color in **System Settings → Colors & Themes → Colors**:

1. **One-Click (GUI):** Right-click the Start button → **Configure Midnight Glass Start Menu…** → click **Sync Accent Color Now**, *or*
2. **CLI:** Run:
   ```bash
   python3 scripts/sync-colors.py --apply
   # Or specify an explicit hex color:
   python3 scripts/sync-colors.py --accent "#a78bfa" --apply
   ```

This updates `Win12Adaptive.colors`, Kvantum (`Win12Dark`), GTK3/GTK4 CSS, the 3-state Start button gradient SVGs, and reloads KWin and `xdg-desktop-portal-kde`.

---

## Uninstallation

```bash
./scripts/uninstall.sh
```

- Restores the configuration snapshot taken on first install: your previous colors, Plasma style, icons, cursor, window decoration, splash screen, Dolphin/Konsole settings, GTK CSS, Dolphin toolbar, and your previous **panel layout** (Plasma restarts briefly to load it). The running session switches back to your previous look immediately.
- Removes every installed theme file from `~/.local/share` and `~/.config`, including the stale Global Theme defaults Plasma keeps in `~/.config/kdedefaults`.
- `--keep-layout` keeps your current panels instead of restoring the old layout. The theme's widgets are removed, and a panel that held its Start Menu is replaced by KDE's default panel so you always keep an app launcher.
- `--no-restore` skips the snapshot and resets to KDE's Breeze Dark look and default panel instead.
- Run both scripts as your normal user (not with `sudo`). Run `install.sh --apply` from a terminal inside your Plasma session.

---

## Known Limitations

- **Dolphin Titlebar & Tabs:** Stock Dolphin uses KWin server-side window decorations, so folder tabs render in a strip directly below the titlebar rather than merged inside the titlebar chrome.
- **Open / Save File Dialogs:** Browser and Flatpak Open/Save pickers are rendered by `xdg-desktop-portal-kde` (`KFileWidget`), not Dolphin. They inherit the opaque dark-gray Kvantum theme and user accent color automatically, though their internal widget layout is fixed by KDE Frameworks.
- **Taskbar Right-Click Menu vs. Start Pins:** Stock Plasma `org.kde.plasma.icontasks` manages its own taskbar pins separately from Start Menu pins; to pin an app to Start, right-click it inside the Start Menu, drag a `.desktop` launcher onto the Pinned grid, or add it in **Configure Midnight Glass Start Menu…**.
- **Accent Color Re-Sync:** Kvantum SVGs, GTK CSS, and the Start button gradient SVG do not auto-regenerate in the background when KDE's accent swatch changes until you click **Sync Accent Color Now** in Start settings (or run `sync-colors.py --apply`).

---

## Translations

All widget text is translatable through KDE's standard KI18n system. Templates live in `po/`, and `scripts/translations.sh` creates, updates and compiles translations into the widgets. See [po/README.md](po/README.md) for the steps.

## Building a Release Archive

```bash
./scripts/package-release.sh 1.0.0
```

Creates a clean distributable `dist/midnight-glass-dark-plasma6-v1.0.0.tar.gz` archive (plus `.sha256` checksum) excluding caches, git metadata, and temporary files.

---

## AI ACKNOWLEDGEMENT
This theme was vibe coded, though I tried to be thorough with my bug-testing.
Found to work on Arch 6.8, Debian 13, Fedora 45 & Kubuntu 26.04.

## License

Released under the [GNU General Public License v3.0 or later](LICENSE) (`GPL-3.0-or-later`).
