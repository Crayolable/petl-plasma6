#!/usr/bin/env bash
set -euo pipefail

# Midnight Glass Dark Theme Suite — User-space installer for KDE Plasma 6 + Kvantum.
# Writes strictly to $XDG_DATA_HOME and $XDG_CONFIG_HOME (never touches /usr).

export PYTHONDONTWRITEBYTECODE=1

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
SUPPORT_DIR="$DATA_DIR/win12-theme"
BACKUP_DIR="$SUPPORT_DIR/backup"

APPLY_THEME=false
USE_MINIMAL=false
INSTALL_GTK=true
INSTALL_DOLPHIN=true
CUSTOM_ACCENT=""

QDBUS_BIN=""
SAVED_LAUNCHERS_JSON=""
SAVED_START_PINS_JSON=""
SAVED_GLASS_MODE=""
SAVED_SEARCH_MODE=""

usage() {
    cat <<EOF
Usage: $0 [--apply] [--minimal] [--no-gtk] [--no-dolphin] [--accent #RRGGBB]
  --apply            Apply Midnight Glass Dark Global Theme, KWin settings, and taskbar layout
  --minimal          Use the centered floating single-island taskbar
  --no-gtk           Skip optional GTK3/GTK4 user CSS overrides
  --no-dolphin       Skip optional Dolphin layout & QSS overrides
  --accent #RRGGBB   Derive accent palette from a hex color (default: current KDE accent)
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --apply) APPLY_THEME=true ;;
            --minimal) USE_MINIMAL=true ;;
            --no-gtk) INSTALL_GTK=false ;;
            --no-dolphin) INSTALL_DOLPHIN=false ;;
            --accent)
                shift
                CUSTOM_ACCENT="${1:-}"
                [[ -n "$CUSTOM_ACCENT" ]] || { echo "Error: --accent requires a hex color (e.g. '#a78bfa')" >&2; exit 1; }
                ;;
            --accent=*) CUSTOM_ACCENT="${1#*=}" ;;
            -h|--help) usage; exit 0 ;;
            *) echo "Unknown option: $1" >&2; exit 1 ;;
        esac
        shift
    done
}

HAS_KVANTUM=true
HAS_AURORAE=true

# Print every Qt 6 plugin directory we know about (one per line) for this distro family.
qt6_plugin_dirs() {
    local d
    local -a _qpp=()
    if [[ -n "${QT_PLUGIN_PATH:-}" ]]; then
        IFS=':' read -r -a _qpp <<< "$QT_PLUGIN_PATH"
        for d in "${_qpp[@]}"; do [[ -n "$d" ]] && echo "$d"; done
    fi
    local qtp
    for qtp in qtpaths6 qtpaths-qt6 /usr/lib/qt6/bin/qtpaths /usr/lib64/qt6/bin/qtpaths; do
        if command -v "$qtp" >/dev/null 2>&1; then
            "$qtp" --plugin-dir 2>/dev/null || true
            break
        fi
    done
    echo /usr/lib64/qt6/plugins                       # Fedora, Bazzite, Aurora, openSUSE, Kalpa
    echo /usr/lib/qt6/plugins                         # Arch, CachyOS, EndeavourOS, Manjaro
    for d in /usr/lib/*-linux-gnu/qt6/plugins; do     # Debian, Ubuntu, KDE neon, Tuxedo OS
        [[ -d "$d" ]] && echo "$d"
    done
    echo /run/current-system/sw/lib/qt-6/plugins      # NixOS system profile
    echo "/etc/profiles/per-user/${USER:-$(id -un)}/lib/qt-6/plugins"
    echo "$HOME/.nix-profile/lib/qt-6/plugins"
}

# Returns 0 if a Qt 6 plugin with the given relative path exists in any plugin directory.
qt6_plugin_exists() {
    local rel="$1" d
    while IFS= read -r d; do
        [[ -n "$d" && -f "$d/$rel" ]] && return 0
    done < <(qt6_plugin_dirs)
    return 1
}

check_kvantum() {
    if qt6_plugin_exists styles/libkvantum.so; then
        return 0
    fi
    HAS_KVANTUM=false
    echo "Warning: the Kvantum Qt 6 style plugin was not found, so apps will use the Breeze style instead." >&2
    echo "         Package names: 'kvantum' (Fedora, Arch), 'kvantum-qt6' (openSUSE)," >&2
    echo "         'qt6-style-kvantum' (Debian, Ubuntu), 'kdePackages.qtstyleplugin-kvantum' (NixOS)." >&2
    echo "         This installer never installs or layers system packages." >&2
}

check_aurorae() {
    # KWin loads QML window decorations through the Aurorae engine, which is a
    # separate package since Plasma 6.4 (org.kde.kdecoration3 since 6.3).
    if qt6_plugin_exists org.kde.kdecoration3/org.kde.kwin.aurorae.so \
        || qt6_plugin_exists org.kde.kdecoration2/org.kde.kwin.aurorae.so; then
        return 0
    fi
    HAS_AURORAE=false
    echo "Warning: KWin's Aurorae decoration engine was not found, so the Midnight Glass window frame" >&2
    echo "         cannot load. App windows keep the Breeze frame instead." >&2
    echo "         Package names: 'aurorae' (Fedora, Arch, NixOS), 'aurorae6' (openSUSE)," >&2
    echo "         'kwin-style-aurorae' (Debian, Ubuntu)." >&2
}

check_environment() {
    if [[ "$(id -u)" -eq 0 ]]; then
        echo "Error: run this installer as your normal user, not as root or with sudo." >&2
        echo "       It only writes to your own ~/.local/share and ~/.config." >&2
        exit 1
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        echo "Error: python3 was not found. It is required to generate the Midnight Glass color palette." >&2
        exit 1
    fi
    if command -v plasmashell >/dev/null 2>&1; then
        local ver major minor
        ver="$(plasmashell --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -n1 || true)"
        if [[ -n "$ver" ]]; then
            major="${ver%%.*}"
            minor="${ver#*.}"
            if (( major < 6 || (major == 6 && minor < 2) )); then
                echo "Warning: Plasma $ver detected. This theme needs KDE Plasma 6.2 or newer." >&2
            fi
        fi
    else
        echo "Warning: plasmashell was not found. Is KDE Plasma 6 installed?" >&2
    fi
}

snapshot_file() {
    local kind="$1"
    local rel="$2"
    local base="$CONF_DIR"
    [[ "$kind" == "data" ]] && base="$DATA_DIR"
    if [[ -f "$base/$rel" ]]; then
        mkdir -p "$(dirname "$BACKUP_DIR/$kind/$rel")"
        cp -a "$base/$rel" "$BACKUP_DIR/$kind/$rel"
        echo "RESTORE:$kind:$rel" >> "$BACKUP_DIR/manifest.txt"
    else
        echo "CREATED:$kind:$rel" >> "$BACKUP_DIR/manifest.txt"
    fi
}

snapshot_user_configs() {
    [[ ! -f "$BACKUP_DIR/.created" ]] || return 0
    # Skip creating a backup if Win12 is already active (e.g. upgrading from a pre-snapshot install),
    # so uninstall.sh resets keys to KDE defaults instead of restoring Win12 settings.
    if [[ -f "$CONF_DIR/Kvantum/kvantum.kvconfig" ]] \
        && grep -qE '^[[:space:]]*theme=Win12Dark([[:space:]]|$)' "$CONF_DIR/Kvantum/kvantum.kvconfig"; then
        return 0
    fi
    if [[ -f "$CONF_DIR/plasmarc" ]] \
        && grep -qE '^[[:space:]]*name=Win12-Adaptive' "$CONF_DIR/plasmarc"; then
        return 0
    fi
    # Plasma writes panel and widget changes to disk up to 10 seconds after they
    # are made (libplasma's CONFIG_SYNC_TIMEOUT). Wait that out so a layout change
    # made just before running the installer is part of the backup.
    if pgrep -u "$(id -u)" -x plasmashell >/dev/null 2>&1; then
        echo "==> Waiting for Plasma to save your current panel layout..."
        sleep 11
    fi
    mkdir -p "$BACKUP_DIR"
    : > "$BACKUP_DIR/manifest.txt"
    local cfg
    # Every user file that install.sh or "plasma-apply-lookandfeel" may change.
    for cfg in \
        Kvantum/kvantum.kvconfig \
        gtk-3.0/gtk.css \
        gtk-4.0/gtk.css \
        kwinrc \
        kdeglobals \
        plasmarc \
        ksplashrc \
        kcminputrc \
        dolphinrc \
        baloofileinformationrc \
        konsolerc \
        plasmanotifyrc \
        plasma-org.kde.plasma.desktop-appletsrc \
        plasmashellrc \
        kdedefaults/package \
        kdedefaults/kdeglobals \
        kdedefaults/kwinrc \
        kdedefaults/plasmarc \
        kdedefaults/ksplashrc \
        kdedefaults/kcminputrc \
        kdedefaults/kscreenlockerrc; do
        snapshot_file "conf" "$cfg"
    done
    local data_file
    for data_file in \
        dolphin/view_properties/global/.directory \
        kxmlgui5/dolphin/dolphinui.rc \
        applications/org.kde.dolphin.desktop \
        dbus-1/services/org.kde.dolphin.FileManager1.service; do
        snapshot_file "data" "$data_file"
    done
    date -u +"%Y-%m-%dT%H:%M:%SZ" > "$BACKUP_DIR/.created"
}

replace_dir() {
    local src="$1"
    local dst_parent="$2"
    local name
    name="$(basename "$src")"
    rm -rf "${dst_parent:?}/${name:?}"
    cp -a "$src" "$dst_parent/"
}

install_theme_packages() {
    echo "==> Installing Midnight Glass Theme Suite into user directories..."
    mkdir -p \
        "$DATA_DIR/color-schemes" \
        "$DATA_DIR/plasma/desktoptheme" \
        "$DATA_DIR/plasma/look-and-feel" \
        "$DATA_DIR/plasma/layout-templates" \
        "$DATA_DIR/plasma/plasmoids" \
        "$DATA_DIR/kwin/decorations" \
        "$DATA_DIR/icons" \
        "$DATA_DIR/wallpapers" \
        "$CONF_DIR/Kvantum" \
        "$SUPPORT_DIR/templates"

    cp -a "$ROOT_DIR/color-schemes/"*.colors "$DATA_DIR/color-schemes/"

    # Plasma Desktop Styles (Glass shares tasks.svg and scaled tray icons with Adaptive)
    rm -rf "$DATA_DIR/plasma/desktoptheme/Win12-Adaptive-Islands"
    replace_dir "$ROOT_DIR/plasma/desktoptheme/Win12-Adaptive" "$DATA_DIR/plasma/desktoptheme"
    replace_dir "$ROOT_DIR/plasma/desktoptheme/Win12-Adaptive-Glass" "$DATA_DIR/plasma/desktoptheme"
    cp -a "$ROOT_DIR/plasma/desktoptheme/Win12-Adaptive/widgets/tasks.svg" \
          "$DATA_DIR/plasma/desktoptheme/Win12-Adaptive-Glass/widgets/"
    cp -a "$ROOT_DIR/plasma/desktoptheme/Win12-Adaptive/icons" \
          "$DATA_DIR/plasma/desktoptheme/Win12-Adaptive-Glass/"

    replace_dir "$ROOT_DIR/plasma/look-and-feel/com.win12.dark.desktop" "$DATA_DIR/plasma/look-and-feel"

    rm -rf "$DATA_DIR/plasma/layout-templates/com.win12.layout.islands"
    for tmpl in "$ROOT_DIR/plasma/layout-templates/"*; do
        replace_dir "$tmpl" "$DATA_DIR/plasma/layout-templates"
    done

    rm -rf "$DATA_DIR/plasma/plasmoids/com.win12.island."*
    for applet in "$ROOT_DIR/plasma/plasmoids/"*; do
        replace_dir "$applet" "$DATA_DIR/plasma/plasmoids"
    done

    replace_dir "$ROOT_DIR/kvantum/Win12Dark" "$CONF_DIR/Kvantum"
    replace_dir "$ROOT_DIR/kwin/decorations/kwin4_decoration_qml_win12dark" "$DATA_DIR/kwin/decorations"
    replace_dir "$ROOT_DIR/icons/Win12-Fluent-Dark" "$DATA_DIR/icons"
    replace_dir "$ROOT_DIR/wallpapers/Win12-Midnight-Ribbon" "$DATA_DIR/wallpapers"

    # Remove legacy prototype files if present
    rm -rf "$DATA_DIR/aurorae/themes/Win12-Dark" "$DATA_DIR/kwin/scripts/win12-island-morph"

    # Standalone palette sync tool + clean source templates
    cp -a "$ROOT_DIR/scripts/sync-colors.py" "$SUPPORT_DIR/sync-colors.py"
    chmod +x "$SUPPORT_DIR/sync-colors.py"
    cp -a "$ROOT_DIR/kvantum/Win12Dark/Win12Dark.svg" "$SUPPORT_DIR/templates/Win12Dark.svg"
    cp -a "$ROOT_DIR/gtk/gtk.css" "$SUPPORT_DIR/templates/gtk.css"

    printf '[General]\ntheme=Win12Dark\n' > "$CONF_DIR/Kvantum/kvantum.kvconfig"

    if [[ "$INSTALL_GTK" == true ]]; then
        mkdir -p "$CONF_DIR/gtk-3.0" "$CONF_DIR/gtk-4.0"
        cp -a "$ROOT_DIR/gtk/gtk.css" "$CONF_DIR/gtk-3.0/gtk.css"
        cp -a "$ROOT_DIR/gtk/gtk.css" "$CONF_DIR/gtk-4.0/gtk.css"
    fi
}

install_dolphin_overrides() {
    [[ "$INSTALL_DOLPHIN" == true ]] || return 0
    local dolphin_bin
    dolphin_bin="$(command -v dolphin 2>/dev/null || true)"
    if [[ -z "$dolphin_bin" ]]; then
        # Never override the FileManager1 D-Bus service or the launcher for a missing Dolphin.
        echo "Note: Dolphin was not found, so the Dolphin layout overrides were skipped."
        INSTALL_DOLPHIN=false
        return 0
    fi
    mkdir -p "$DATA_DIR/kxmlgui5/dolphin" "$DATA_DIR/applications" "$DATA_DIR/dbus-1/services"
    cp -a "$ROOT_DIR/dolphin/dolphinui.rc" "$DATA_DIR/kxmlgui5/dolphin/dolphinui.rc"
    cp -a "$ROOT_DIR/dolphin/dolphin-win12.qss" "$CONF_DIR/win12-dolphin.qss"

    local sys_desktop="" xdir
    IFS=':' read -r -a xdg_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for xdir in "${xdg_dirs[@]}" /usr/share; do
        if [[ -n "$xdir" && -f "$xdir/applications/org.kde.dolphin.desktop" ]]; then
            sys_desktop="$xdir/applications/org.kde.dolphin.desktop"
            break
        fi
    done

    if [[ -n "$sys_desktop" ]]; then
        sed "s|^Exec=\([^ ]*dolphin\)\( .*\)\?$|Exec=\1 -stylesheet \"$CONF_DIR/win12-dolphin.qss\"\2|" \
            "$sys_desktop" > "$DATA_DIR/applications/org.kde.dolphin.desktop"
    fi

    cat > "$DATA_DIR/dbus-1/services/org.kde.dolphin.FileManager1.service" <<EOF
[D-BUS Service]
Name=org.freedesktop.FileManager1
Exec=$dolphin_bin --daemon -stylesheet "$CONF_DIR/win12-dolphin.qss"
EOF
}

sync_palette() {
    local apply_flag="${1:-}"
    command -v python3 >/dev/null 2>&1 && [[ -f "$SUPPORT_DIR/sync-colors.py" ]] || return 0
    local args=()
    [[ -n "$CUSTOM_ACCENT" ]] && args+=(--accent "$CUSTOM_ACCENT")
    [[ -n "$apply_flag" ]] && args+=("$apply_flag")
    python3 "$SUPPORT_DIR/sync-colors.py" "${args[@]}" || true
}

detect_qdbus() {
    local qcand
    for qcand in qdbus-qt6 qdbus6 /usr/lib/qt6/bin/qdbus /usr/lib/qt6/bin/qdbus6 qdbus; do
        if [[ "$qcand" == /* ]]; then
            [[ -x "$qcand" ]] && { QDBUS_BIN="$qcand"; return 0; }
        elif command -v "$qcand" >/dev/null 2>&1; then
            QDBUS_BIN="$qcand"
            return 0
        fi
    done
}

plasma_eval_js() {
    local script="$1"
    if [[ -n "$QDBUS_BIN" ]]; then
        "$QDBUS_BIN" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$script" >/dev/null 2>&1 || true
    elif command -v gdbus >/dev/null 2>&1; then
        gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell \
            --method org.kde.PlasmaShell.evaluateScript "$script" >/dev/null 2>&1 || true
    elif command -v dbus-send >/dev/null 2>&1; then
        dbus-send --session --type=method_call --dest=org.kde.plasmashell \
            /PlasmaShell org.kde.PlasmaShell.evaluateScript "string:$script" >/dev/null 2>&1 || true
    fi
}

kwin_dbus_call() {
    local obj_path="$1"
    local method="$2"
    local arg="${3:-}"
    if [[ -n "$QDBUS_BIN" ]]; then
        if [[ -n "$arg" ]]; then
            "$QDBUS_BIN" org.kde.KWin "$obj_path" "$method" "$arg" >/dev/null 2>&1 || true
        else
            "$QDBUS_BIN" org.kde.KWin "$obj_path" "$method" >/dev/null 2>&1 || true
        fi
    elif command -v dbus-send >/dev/null 2>&1; then
        if [[ -n "$arg" ]]; then
            dbus-send --session --type=method_call --dest=org.kde.KWin "$obj_path" "$method" "string:$arg" >/dev/null 2>&1 || true
        else
            dbus-send --session --type=method_call --dest=org.kde.KWin "$obj_path" "$method" >/dev/null 2>&1 || true
        fi
    fi
}

capture_widget_state() {
    command -v python3 >/dev/null 2>&1 && [[ -f "$CONF_DIR/plasma-org.kde.plasma.desktop-appletsrc" ]] || return 0
    local env_block
    env_block="$(python3 - "$CONF_DIR/plasma-org.kde.plasma.desktop-appletsrc" "$DATA_DIR" <<'PY'
import json, os, shlex, sys
from pathlib import Path

text = Path(sys.argv[1]).read_text(encoding="utf-8", errors="ignore")
app_dirs = [
    Path(sys.argv[2]) / "applications",
    Path.home() / ".local/share/flatpak/exports/share/applications",
    Path("/var/lib/flatpak/exports/share/applications"),
    Path("/usr/local/share/applications"),
    Path("/usr/share/applications"),
]
for d in os.environ.get("XDG_DATA_DIRS", "").split(":"):
    if d.strip():
        p = Path(d.strip()) / "applications"
        if p not in app_dirs:
            app_dirs.append(p)

def desktop_exists(entry: str) -> bool:
    if entry.startswith("preferred://"):
        return True
    name = entry[len("applications:"):] if entry.startswith("applications:") else entry
    return name.endswith(".desktop") and any((d / name).is_file() for d in app_dirs)

sections, cur = {}, None
for line in text.splitlines():
    s = line.strip()
    if s.startswith("[") and s.endswith("]"):
        cur = s
        sections[cur] = {}
    elif cur and "=" in line:
        k, v = line.split("=", 1)
        sections[cur][k.strip()] = v.strip()

launchers, start_pins, glass_mode, search_mode = "", "", "", ""
for hdr, vals in sections.items():
    plugin = vals.get("plugin", "")
    gen = sections.get(hdr + "[Configuration][General]", {})
    if plugin in ("org.kde.plasma.icontasks", "org.kde.plasma.taskmanager") and not launchers:
        items = [x.strip() for x in gen.get("launchers", "").split(",") if x.strip() and desktop_exists(x.strip())]
        if items:
            launchers = json.dumps(items)
    elif plugin == "com.win12.startmenu":
        if not start_pins and "pinnedApps" in gen:
            pins = [x.strip() for x in gen.get("pinnedApps", "").split(",") if x.strip() and desktop_exists(x.strip())]
            if pins or gen.get("pinsInitialized", "").lower() == "true":
                start_pins = json.dumps(pins)
        if not glass_mode and "glassTransparency" in gen:
            glass_mode = "true" if gen["glassTransparency"].lower() == "true" else "false"
    elif plugin == "com.win12.searchpill" and not search_mode:
        if gen.get("displayMode", "").isdigit():
            search_mode = gen["displayMode"]

print(f"SAVED_LAUNCHERS_JSON={shlex.quote(launchers)}")
print(f"SAVED_START_PINS_JSON={shlex.quote(start_pins)}")
print(f"SAVED_GLASS_MODE={shlex.quote(glass_mode)}")
print(f"SAVED_SEARCH_MODE={shlex.quote(search_mode)}")
PY
)" || true
    if [[ -n "$env_block" ]]; then
        eval "$env_block"
    fi
}

apply_kde_config() {
    command -v kwriteconfig6 >/dev/null 2>&1 || return 0

    local has_noto=true
    if command -v fc-list >/dev/null 2>&1 && ! fc-list : family 2>/dev/null | grep -qi "Noto Sans"; then
        has_noto=false
    fi

    kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
    kwriteconfig6 --file kwinrc --group Plugins --key contrastEnabled true
    kwriteconfig6 --file kwinrc --group Plugins --key win12-island-morphEnabled false
    if [[ "$SAVED_GLASS_MODE" == "true" ]]; then
        kwriteconfig6 --file kwinrc --group Effect-blur --key BlurStrength 6
        kwriteconfig6 --file kwinrc --group Effect-blur --key NoiseStrength 1
    else
        kwriteconfig6 --file kwinrc --group Effect-blur --key BlurStrength 15
        kwriteconfig6 --file kwinrc --group Effect-blur --key NoiseStrength 6
    fi

    [[ "$has_noto" == true ]] && kwriteconfig6 --file kdeglobals --group WM --key activeFont "Noto Sans,11,-1,5,500,0,0,0,0,0"
    kwriteconfig6 --file konsolerc --group MainWindow --key MenuBar Disabled
    kwriteconfig6 --file plasmanotifyrc --group Notifications --key PopupPosition CloseToWidget

    [[ "$INSTALL_DOLPHIN" == true ]] || return 0
    kwriteconfig6 --file dolphinrc --group MainWindow --key MenuBar Disabled
    kwriteconfig6 --file dolphinrc --group General --key EditableUrl false
    kwriteconfig6 --file dolphinrc --group General --key ShowFullPath false
    kwriteconfig6 --file dolphinrc --group General --key ShowStatusBar FullWidth
    kwriteconfig6 --file dolphinrc --group General --key ShowZoomSlider true
    kwriteconfig6 --file dolphinrc --group General --key ShowSpaceInfo false
    kwriteconfig6 --file dolphinrc --group General --key GlobalViewProps true
    kwriteconfig6 --file dolphinrc --group DetailsMode --key IconSize 22
    kwriteconfig6 --file dolphinrc --group DetailsMode --key PreviewSize 24
    kwriteconfig6 --file dolphinrc --group DetailsMode --key ExpandableFolders false
    kwriteconfig6 --file dolphinrc --group IconsMode --key IconSize 64
    kwriteconfig6 --file dolphinrc --group IconsMode --key PreviewSize 80
    kwriteconfig6 --file dolphinrc --group PlacesPanel --key IconSize 20
    kwriteconfig6 --file dolphinrc --group InformationPanel --key previewsShown true
    kwriteconfig6 --file dolphinrc --group InformationPanel --key dateFormat ShortFormat
    if [[ "$has_noto" == true ]]; then
        kwriteconfig6 --file dolphinrc --group DetailsMode --key UseSystemFont false
        kwriteconfig6 --file dolphinrc --group DetailsMode --key Font "Noto Sans,10,-1,5,400,0,0,0,0,0"
        kwriteconfig6 --file dolphinrc --group IconsMode --key UseSystemFont false
        kwriteconfig6 --file dolphinrc --group IconsMode --key Font "Noto Sans,11,-1,5,400,0,0,0,0,0"
    fi

    local key
    for key in rating "kfileitem#rating" userComment "kfileitem#comment" "kfileitem#accessed" \
               "kfileitem#created" "kfileitem#owner" "kfileitem#group" "kfileitem#permissions" \
               "kfileitem#hiddenItems" lineCount tags "kfileitem#tags"; do
        kwriteconfig6 --file baloofileinformationrc --group Show --key "$key" false
    done
    for key in "kfileitem#type" "kfileitem#size" "kfileitem#modified"; do
        kwriteconfig6 --file baloofileinformationrc --group Show --key "$key" true
    done

    mkdir -p "$DATA_DIR/dolphin/view_properties/global"
    kwriteconfig6 --file "$DATA_DIR/dolphin/view_properties/global/.directory" --group Dolphin --key ViewMode 1
}

apply_panel_layout() {
    local panel_template="com.win12.layout.singlebar"
    [[ "$USE_MINIMAL" == true ]] && panel_template="com.win12.layout.minimal"
    plasma_eval_js "panels().forEach(p => p.remove()); loadTemplate(\"$panel_template\");"

    [[ -n "$SAVED_LAUNCHERS_JSON$SAVED_START_PINS_JSON$SAVED_GLASS_MODE$SAVED_SEARCH_MODE" ]] || return 0
    local js="panels().forEach(function(p) { p.widgets().forEach(function(w) {"
    if [[ -n "$SAVED_LAUNCHERS_JSON" ]]; then
        js+=" if (w.type === 'org.kde.plasma.icontasks' || w.type === 'org.kde.plasma.taskmanager') { w.currentConfigGroup = ['General']; w.writeConfig('launchers', $SAVED_LAUNCHERS_JSON); }"
    fi
    if [[ -n "$SAVED_START_PINS_JSON" || -n "$SAVED_GLASS_MODE" ]]; then
        js+=" if (w.type === 'com.win12.startmenu') { w.currentConfigGroup = ['General'];"
        [[ -n "$SAVED_START_PINS_JSON" ]] && js+=" w.writeConfig('pinnedApps', $SAVED_START_PINS_JSON); w.writeConfig('pinsInitialized', true);"
        [[ -n "$SAVED_GLASS_MODE" ]] && js+=" w.writeConfig('glassTransparency', $SAVED_GLASS_MODE);"
        js+=" }"
    fi
    if [[ -n "$SAVED_SEARCH_MODE" ]]; then
        js+=" if (w.type === 'com.win12.searchpill') { w.currentConfigGroup = ['General']; w.writeConfig('displayMode', $SAVED_SEARCH_MODE); }"
    fi
    js+=" }); });"
    plasma_eval_js "$js"
}

reload_desktop() {
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$DATA_DIR/applications" >/dev/null 2>&1 || true
    command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true

    if [[ "$INSTALL_DOLPHIN" == true ]]; then
        pkill -x dolphin >/dev/null 2>&1 || true
        command -v kwriteconfig6 >/dev/null 2>&1 && kwriteconfig6 --file dolphinrc --group MainWindow --key State --delete >/dev/null 2>&1 || true
    fi

    # Cycle decoration briefly to flush KWin's in-memory QML decoration cache
    if [[ "$HAS_AURORAE" == true ]] && command -v kwriteconfig6 >/dev/null 2>&1; then
        kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
        kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
        kwin_dbus_call /KWin org.kde.KWin.reconfigure
        sleep 0.4
        kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae
        kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme kwin4_decoration_qml_win12dark
    fi
    kwin_dbus_call /KWin org.kde.KWin.reconfigure
    kwin_dbus_call /Effects org.kde.kwin.Effects.reconfigureEffect blur
    kwin_dbus_call /Effects org.kde.kwin.Effects.reconfigureEffect contrast
    kwin_dbus_call /Scripting org.kde.kwin.Scripting.unloadScript win12-island-morph

    if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
        systemctl --user is-active --quiet plasma-plasmashell.service || systemctl --user start plasma-plasmashell.service || true
        systemctl --user try-restart plasma-xdg-desktop-portal-kde.service >/dev/null 2>&1 || true
    fi
}

validate_accent() {
    [[ -n "$CUSTOM_ACCENT" ]] || return 0
    if [[ ! "$CUSTOM_ACCENT" =~ ^#[0-9A-Fa-f]{6}$ && ! "$CUSTOM_ACCENT" =~ ^[0-9]{1,3},[0-9]{1,3},[0-9]{1,3}$ ]]; then
        echo "Error: --accent must look like '#a78bfa' or '167,139,250' (got '$CUSTOM_ACCENT')." >&2
        exit 1
    fi
}

# Undo the parts of the Global Theme that cannot work on this system.
apply_capability_fallbacks() {
    command -v kwriteconfig6 >/dev/null 2>&1 || return 0
    if [[ "$HAS_KVANTUM" != true ]]; then
        kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle Breeze
    fi
    if [[ "$HAS_AURORAE" != true ]]; then
        kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
        kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
    fi
}

main() {
    parse_args "$@"
    validate_accent
    check_environment
    if [[ "$APPLY_THEME" == true && -z "${WAYLAND_DISPLAY:-}" && -z "${DISPLAY:-}" ]]; then
        echo "Error: --apply must be run from a terminal inside your Plasma session." >&2
        echo "       Run it without --apply to only install the files." >&2
        exit 1
    fi
    check_kvantum
    check_aurorae
    snapshot_user_configs
    install_theme_packages
    install_dolphin_overrides

    # Pre-generate Win12Adaptive.colors and tinted assets even for file-only installs
    sync_palette >/dev/null
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/icon-cache.kcache" "${XDG_CACHE_HOME:-$HOME/.cache}/plasma_theme_Win12"*".kcache" 2>/dev/null || true
    command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f -t "$DATA_DIR/icons/Win12-Fluent-Dark" >/dev/null 2>&1 || true

    if [[ "$APPLY_THEME" == true ]]; then
        echo "==> Applying Midnight Glass Dark settings via stock KDE tools..."
        detect_qdbus
        capture_widget_state
        apply_kde_config

        if command -v plasma-apply-lookandfeel >/dev/null 2>&1; then
            if [[ -z "$CUSTOM_ACCENT" ]] && command -v kreadconfig6 >/dev/null 2>&1; then
                CUSTOM_ACCENT="$(kreadconfig6 --file kdeglobals --group General --key AccentColor 2>/dev/null || true)"
                [[ -n "$CUSTOM_ACCENT" ]] || CUSTOM_ACCENT="$(kreadconfig6 --file kdeglobals --group Colors:Selection --key BackgroundNormal 2>/dev/null || true)"
            fi
            plasma-apply-lookandfeel -a com.win12.dark.desktop || true
        fi

        if [[ "$SAVED_GLASS_MODE" == "true" ]] && command -v plasma-apply-desktoptheme >/dev/null 2>&1; then
            plasma-apply-desktoptheme Win12-Adaptive-Glass >/dev/null 2>&1 || true
        fi

        apply_capability_fallbacks
        sync_palette --apply
        sleep 1
        apply_panel_layout
        reload_desktop
        echo "==> Done! Midnight Glass Dark is now active. Run ./scripts/uninstall.sh at any time to go back."
    else
        echo "==> Done! Activate it in System Settings -> Colors & Themes -> Global Theme -> 'Midnight Glass Dark',"
        echo "    or run '$0 --apply' to also set up the Midnight Glass taskbar."
    fi
}

main "$@"
