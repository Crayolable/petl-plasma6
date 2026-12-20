#!/usr/bin/env python3
"""
Synchronize the Midnight Glass Dark palette (KDE colors, Kvantum, GTK3/4, Start icon)
to the user's chosen KDE accent color or an explicit --accent hex value.
Uses Python 3 stdlib only.
"""

import argparse
import colorsys
import configparser
import os
import re
import shutil
import subprocess
from pathlib import Path

RGB = tuple[int, int, int]
DEFAULT_ACCENT: RGB = (76, 194, 255)  # #4cc2ff

# Neutral dark mode surface hierarchy
NEUTRAL_SURFACES: dict[str, RGB] = {
    "window_bg": (32, 32, 32),        # #202020 — Window & titlebar
    "window_alt": (39, 39, 39),       # #272727
    "window_inactive": (24, 24, 24),  # #181818 — Inactive titlebar
    "comp_bg": (36, 36, 36),          # #242424 — Classic frosted charcoal base
    "comp_alt": (44, 44, 44),         # #2c2c2c
    "view_bg": (25, 25, 25),          # #191919 — Main list/file view
    "view_alt": (25, 25, 25),         # #191919 — Flat list canvas
    "toolbar_bg": (42, 42, 42),       # #2a2a2a — Toolbar & button surfaces
    "toolbar_alt": (50, 50, 50),      # #323232
    "menu_bg": (36, 36, 36),          # #242424 — Context menus & popups
    "light": (62, 62, 62),            # #3e3e3e
    "mid_light": (50, 50, 50),        # #323232
    "mid": (40, 40, 40),              # #282828
    "dark": (16, 16, 16),             # #101010
    "inactive_hl": (56, 56, 56),      # #383838
    "fg_normal": (243, 243, 243),     # #f3f3f3
    "fg_inactive": (158, 158, 158),   # #9e9e9e
}


def parse_color(val: str) -> RGB | None:
    if not val:
        return None
    val = val.strip().strip('"').strip("'")
    if val.startswith("#") and len(val) == 7:
        try:
            return (int(val[1:3], 16), int(val[3:5], 16), int(val[5:7], 16))
        except ValueError:
            return None
    parts = [p.strip() for p in val.split(",")]
    if len(parts) >= 3:
        try:
            return (
                max(0, min(255, int(parts[0]))),
                max(0, min(255, int(parts[1]))),
                max(0, min(255, int(parts[2]))),
            )
        except ValueError:
            return None
    return None


def read_kde_accent(conf_dir: Path) -> RGB | None:
    kdeglobals = conf_dir / "kdeglobals"
    if not kdeglobals.is_file():
        return None
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        cp.read(kdeglobals, encoding="utf-8")
    except Exception:
        return None
    for section, key in (("General", "AccentColor"), ("Colors:Selection", "BackgroundNormal")):
        if cp.has_option(section, key):
            rgb = parse_color(cp.get(section, key))
            if rgb is not None:
                return rgb
    return None


def rgb_to_hex(rgb: RGB) -> str:
    return f"#{rgb[0]:02x}{rgb[1]:02x}{rgb[2]:02x}"


def rgb_to_csv(rgb: RGB) -> str:
    return f"{rgb[0]},{rgb[1]},{rgb[2]}"


def hls_to_rgb255(h: float, l: float, s: float) -> RGB:
    r, g, b = colorsys.hls_to_rgb(h % 1.0, max(0.0, min(1.0, l)), max(0.0, min(1.0, s)))
    return (round(r * 255), round(g * 255), round(b * 255))


def derive_palette(accent_rgb: RGB) -> dict[str, RGB]:
    h, l, s = colorsys.rgb_to_hls(*(ch / 255.0 for ch in accent_rgb))
    accent_l = max(0.55, min(0.72, l))
    accent_s = max(s, 0.55) if s > 0.12 else s

    palette = dict(NEUTRAL_SURFACES)
    palette.update({
        "accent": hls_to_rgb255(h, accent_l, accent_s),
        "accent_hover": hls_to_rgb255(h, min(0.80, accent_l + 0.08), accent_s),
        "accent_alt": hls_to_rgb255(h, max(0.38, accent_l - 0.18), accent_s),
        "accent_pale": hls_to_rgb255(h, min(0.84, accent_l + 0.16), min(1.0, accent_s)),
        "accent_hover_hi": hls_to_rgb255(h, min(0.92, accent_l + 0.26), min(1.0, accent_s)),
        "accent_deep": hls_to_rgb255(h, max(0.24, accent_l - 0.34), min(1.0, accent_s)),
        "fg_on_accent": (12, 12, 12) if accent_l > 0.56 else (255, 255, 255),
    })
    return palette


def _color_group(
    section: str,
    bg_normal: str,
    bg_alt: str,
    fg_normal: str,
    fg_inactive: str,
    accent: str,
    accent_hover: str,
    fg_active: str | None = None,
    fg_link: str | None = None,
    selection_tones: bool = False,
) -> str:
    neg = "255,180,180" if selection_tones else "255,107,107"
    neu = "255,220,150" if selection_tones else "245,158,11"
    pos = "180,255,220" if selection_tones else "52,211,153"
    vis = "220,200,255" if selection_tones else "167,139,250"
    return (
        f"[{section}]\n"
        f"BackgroundAlternate={bg_alt}\n"
        f"BackgroundNormal={bg_normal}\n"
        f"DecorationFocus={accent}\n"
        f"DecorationHover={accent_hover}\n"
        f"ForegroundActive={fg_active or accent}\n"
        f"ForegroundInactive={fg_inactive}\n"
        f"ForegroundLink={fg_link or accent}\n"
        f"ForegroundNegative={neg}\n"
        f"ForegroundNeutral={neu}\n"
        f"ForegroundNormal={fg_normal}\n"
        f"ForegroundPositive={pos}\n"
        f"ForegroundVisited={vis}\n"
    )


def write_kde_colorscheme(pal: dict[str, RGB], out_path: Path) -> None:
    c = {k: rgb_to_csv(v) for k, v in pal.items()}
    blocks = [
        (
            "[ColorEffects:Disabled]\n"
            "Color=50,58,76\nColorAmount=0\nColorEffect=0\n"
            "ContrastAmount=0.65\nContrastEffect=1\nIntensityAmount=0.1\nIntensityEffect=2\n"
        ),
        (
            "[ColorEffects:Inactive]\n"
            f"ChangeSelectionColor=true\nColor={c['window_bg']}\nColorAmount=0.025\nColorEffect=2\n"
            "ContrastAmount=0.1\nContrastEffect=2\nEnable=false\nIntensityAmount=0\nIntensityEffect=0\n"
        ),
        _color_group("Colors:Button", c["toolbar_bg"], c["toolbar_alt"], c["fg_normal"], c["fg_inactive"], c["accent"], c["accent_hover"]),
        _color_group("Colors:Complementary", c["comp_bg"], c["comp_alt"], c["fg_normal"], c["fg_inactive"], c["accent"], c["accent_hover"]),
        _color_group("Colors:Header", c["window_bg"], c["window_bg"], c["fg_normal"], c["fg_inactive"], c["accent"], c["accent_hover"]),
        _color_group("Colors:Header][Inactive", c["window_inactive"], c["window_inactive"], "180,180,180", c["fg_inactive"], c["accent"], c["accent_hover"]),
        _color_group(
            "Colors:Selection", c["accent"], c["accent_alt"], c["fg_on_accent"], "224,224,224",
            c["accent"], c["accent_hover"], fg_active=c["fg_on_accent"], fg_link=c["fg_on_accent"], selection_tones=True,
        ),
        _color_group("Colors:Tooltip", c["menu_bg"], c["window_alt"], c["fg_normal"], c["fg_inactive"], c["accent"], c["accent_hover"]),
        _color_group("Colors:View", c["view_bg"], c["view_alt"], c["fg_normal"], c["fg_inactive"], c["accent"], c["accent_hover"]),
        _color_group("Colors:Window", c["window_bg"], c["window_alt"], c["fg_normal"], c["fg_inactive"], c["accent"], c["accent_hover"]),
        "[General]\nColorScheme=Win12Adaptive\nName=Midnight Glass Adaptive (User Accent)\nshadeSortColumn=true\n",
        "[KDE]\ncontrast=4\n",
        (
            "[WM]\n"
            f"activeBackground={c['window_bg']}\nactiveBlend={c['fg_normal']}\nactiveForeground={c['fg_normal']}\n"
            f"inactiveBackground={c['window_inactive']}\ninactiveBlend={c['fg_inactive']}\ninactiveForeground={c['fg_inactive']}\n"
        ),
    ]
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(blocks), encoding="utf-8")


def find_template(rel_repo: str, template_name: str, data_dir: Path) -> Path | None:
    script_dir = Path(__file__).resolve().parent
    for cand in (
        script_dir.parent / rel_repo,
        script_dir / "templates" / template_name,
        data_dir / "win12-theme" / "templates" / template_name,
    ):
        if cand.is_file():
            return cand
    return None


def patch_kvantum(pal: dict[str, RGB], kv_dir: Path, data_dir: Path) -> None:
    h = {k: rgb_to_hex(v) for k, v in pal.items()}
    kvconfig = kv_dir / "Win12Dark.kvconfig"
    if kvconfig.is_file():
        text = kvconfig.read_text(encoding="utf-8")
        kv_keys = {
            "window.color": h["window_bg"],
            "base.color": h["view_bg"],
            "alt.base.color": h["view_alt"],
            "button.color": h["toolbar_bg"],
            "light.color": h["light"],
            "mid.light.color": h["mid_light"],
            "dark.color": h["dark"],
            "mid.color": h["mid"],
            "highlight.color": h["accent"],
            "inactive.highlight.color": h["inactive_hl"],
            "tooltip.base.color": h["menu_bg"],
            "link.color": h["accent"],
        }
        for key, val in kv_keys.items():
            text = re.sub(rf"(?m)^{re.escape(key)}=#[0-9a-fA-F]{{6}}$", f"{key}={val}", text)
        kvconfig.write_text(text, encoding="utf-8")

    kvsvg = kv_dir / "Win12Dark.svg"
    svg_src = find_template("kvantum/Win12Dark/Win12Dark.svg", "Win12Dark.svg", data_dir)
    if svg_src is not None and kv_dir.is_dir():
        svg = svg_src.read_text(encoding="utf-8")
    elif kvsvg.is_file():
        svg = kvsvg.read_text(encoding="utf-8")
    else:
        return

    for old_hex, new_hex in {
        "#0f1526": h["window_bg"],
        "#131724": h["view_bg"],
        "#101628": h["menu_bg"],
        "#161923": h["menu_bg"],
        "#232836": h["toolbar_bg"],
        "#4cc2ff": h["accent"],
    }.items():
        svg = svg.replace(old_hex, new_hex)
    kvsvg.write_text(svg, encoding="utf-8")


def patch_gtk(pal: dict[str, RGB], conf_dir: Path, data_dir: Path) -> None:
    h = {k: rgb_to_hex(v) for k, v in pal.items()}
    gtk_tpl = find_template("gtk/gtk.css", "gtk.css", data_dir)
    tokens = {
        "window_bg_color": h["window_bg"],
        "window_fg_color": h["fg_normal"],
        "view_bg_color": h["view_bg"],
        "view_fg_color": h["fg_normal"],
        "headerbar_bg_color": h["window_bg"],
        "headerbar_fg_color": h["fg_normal"],
        "popover_bg_color": h["menu_bg"],
        "popover_fg_color": h["fg_normal"],
        "accent_bg_color": h["accent"],
        "accent_color": h["accent"],
        "accent_fg_color": h["fg_on_accent"],
    }
    for sub in ("gtk-3.0", "gtk-4.0"):
        css = conf_dir / sub / "gtk.css"
        if not css.is_file():
            continue
        text = gtk_tpl.read_text(encoding="utf-8") if gtk_tpl is not None else css.read_text(encoding="utf-8")
        for token, hex_val in tokens.items():
            text = re.sub(
                rf"(?m)^(@define-color\s+{re.escape(token)}\s+)#[0-9a-fA-F]{{6}}(\s*;)",
                rf"\g<1>{hex_val}\2",
                text,
            )
        css.write_text(text, encoding="utf-8")


def patch_start_icons(pal: dict[str, RGB], data_dir: Path) -> None:
    h = {k: rgb_to_hex(v) for k, v in pal.items()}
    apps_dir = data_dir / "icons" / "Win12-Fluent-Dark" / "apps" / "scalable"
    icon_stops = {
        "start-here-win12.svg": (h["accent_pale"], h["accent"], h["accent_alt"]),
        "start-here-win12-hover.svg": (h["accent_hover_hi"], h["accent_hover"], h["accent"]),
        "start-here-win12-active.svg": (h["accent"], h["accent_alt"], h["accent_deep"]),
    }
    for filename, (c_hi, c_mid, c_lo) in icon_stops.items():
        svg_path = apps_dir / filename
        if not svg_path.is_file():
            continue
        text = svg_path.read_text(encoding="utf-8")
        for stop_id, color in (("stop-hi", c_hi), ("stop-mid", c_mid), ("stop-lo", c_lo)):
            text = re.sub(rf'(<stop id="{stop_id}"[^>]*stop-color=")#[0-9a-fA-F]{{6}}(")', rf"\g<1>{color}\2", text)
        svg_path.write_text(text, encoding="utf-8")

    icon_cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "icon-cache.kcache"
    if icon_cache.exists():
        try:
            icon_cache.unlink()
        except OSError:
            pass


def current_color_scheme() -> str:
    if not shutil.which("kreadconfig6"):
        return ""
    res = subprocess.run(
        ["kreadconfig6", "--file", "kdeglobals", "--group", "General", "--key", "ColorScheme"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        check=False,
    )
    return res.stdout.strip()


def apply_live_reload(accent: RGB) -> None:
    # Plasma recolors selection/focus colors from kdeglobals [General] AccentColor whenever a
    # scheme is applied, so the new accent must be stored before the scheme is (re)applied.
    if shutil.which("kwriteconfig6"):
        subprocess.run(
            ["kwriteconfig6", "--file", "kdeglobals", "--group", "General", "--key", "AccentColor", rgb_to_csv(accent)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    if shutil.which("plasma-apply-colorscheme"):
        # plasma-apply-colorscheme does nothing when the requested scheme is already active,
        # so the regenerated Win12Adaptive.colors would not reach running apps. Switch away
        # briefly to force Plasma to re-read the file.
        if current_color_scheme() == "Win12Adaptive":
            subprocess.run(["plasma-apply-colorscheme", "BreezeDark"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run(["plasma-apply-colorscheme", "Win12Adaptive"], check=False)

    for cand in ("qdbus-qt6", "qdbus6", "/usr/lib/qt6/bin/qdbus", "/usr/lib/qt6/bin/qdbus6", "qdbus"):
        qbin = cand if cand.startswith("/") and Path(cand).is_file() else shutil.which(cand)
        if qbin:
            subprocess.run([qbin, "org.kde.KWin", "/KWin", "reconfigure"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            break
    else:
        if shutil.which("dbus-send"):
            subprocess.run(
                ["dbus-send", "--session", "--type=method_call", "--dest=org.kde.KWin", "/KWin", "org.kde.KWin.reconfigure"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )

    if shutil.which("systemctl"):
        if subprocess.run(["systemctl", "--user", "show-environment"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
            subprocess.run(
                ["systemctl", "--user", "try-restart", "plasma-xdg-desktop-portal-kde.service"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )


def main() -> int:
    parser = argparse.ArgumentParser(description="Sync Midnight Glass Dark palette to the user's KDE accent color.")
    parser.add_argument("--accent", help="Hex (#RRGGBB) or R,G,B accent color (defaults to ~/.config/kdeglobals)")
    parser.add_argument("--apply", action="store_true", help="Apply Win12Adaptive and reload KWin immediately")
    args = parser.parse_args()

    data_dir = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    conf_dir = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")

    if args.accent:
        accent = parse_color(args.accent)
        if accent is None:
            parser.error(f"--accent must look like '#a78bfa' or '167,139,250' (got {args.accent!r})")
    else:
        accent = read_kde_accent(conf_dir)
    if accent is None:
        accent = DEFAULT_ACCENT

    pal = derive_palette(accent)
    write_kde_colorscheme(pal, data_dir / "color-schemes" / "Win12Adaptive.colors")
    patch_kvantum(pal, conf_dir / "Kvantum" / "Win12Dark", data_dir)
    patch_gtk(pal, conf_dir, data_dir)
    patch_start_icons(pal, data_dir)

    print(
        f"==> Synced Midnight Glass Adaptive palette from {rgb_to_hex(accent)} "
        f"(titlebar={rgb_to_hex(pal['window_bg'])}, toolbar={rgb_to_hex(pal['toolbar_bg'])}, view={rgb_to_hex(pal['view_bg'])})"
    )

    if args.apply:
        apply_live_reload(accent)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
