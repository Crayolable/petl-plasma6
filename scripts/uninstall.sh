#!/usr/bin/env bash
set -euo pipefail

# Midnight Glass Dark Theme Suite — Clean User-Space Uninstaller & Config Restorer
# Only touches files in $XDG_DATA_HOME and $XDG_CONFIG_HOME (never /usr, never system packages).

RESTORE_CONFIGS=true
RESTORE_LAYOUT=true
while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-restore) RESTORE_CONFIGS=false ;;
        --keep-layout) RESTORE_LAYOUT=false ;;
        -h|--help)
            echo "Usage: $0 [--no-restore] [--keep-layout]"
            echo "  --no-restore    Remove theme files and reset Midnight Glass keys to KDE defaults instead of"
            echo "                  restoring the configuration snapshot taken before the first install"
            echo "  --keep-layout   Keep your current panels (Midnight Glass widgets are still removed) instead of"
            echo "                  restoring the panel layout you had before installing"
            exit 0
            ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

if [[ "$(id -u)" -eq 0 ]]; then
    echo "Error: run this uninstaller as your normal user, not as root or with sudo." >&2
    exit 1
fi

DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
SUPPORT_DIR="$DATA_DIR/win12-theme"
BACKUP_DIR="$SUPPORT_DIR/backup"
MANIFEST="$BACKUP_DIR/manifest.txt"
LAYOUT_FILES=(plasma-org.kde.plasma.desktop-appletsrc plasmashellrc)
LNF_DEFAULT_FILES=(package kdeglobals kwinrc plasmarc ksplashrc kcminputrc kscreenlockerrc)

QDBUS_BIN=""
PLASMA_STOPPED_VIA=""
DO_RESTORE=false
DO_LAYOUT_RESTORE=false

backup_is_win12_tainted() {
    [[ -f "$BACKUP_DIR/conf/Kvantum/kvantum.kvconfig" ]] \
        && grep -qE '^[[:space:]]*theme=Win12Dark([[:space:]]|$)' "$BACKUP_DIR/conf/Kvantum/kvantum.kvconfig" && return 0
    [[ -f "$BACKUP_DIR/conf/plasmarc" ]] \
        && grep -qE '^[[:space:]]*name=Win12-Adaptive' "$BACKUP_DIR/conf/plasmarc" && return 0
    [[ -f "$BACKUP_DIR/conf/kdeglobals" ]] \
        && grep -qE '^[[:space:]]*(ColorScheme=Win12|Theme=Win12-Fluent-Dark)' "$BACKUP_DIR/conf/kdeglobals" && return 0
    return 1
}

# True if the snapshot manifest has an entry (RESTORE or CREATED) for this config file.
manifest_has_conf() {
    [[ -f "$MANIFEST" ]] && grep -qxE "(RESTORE|CREATED):conf:$1" "$MANIFEST"
}

is_layout_file() {
    local f
    for f in "${LAYOUT_FILES[@]}"; do
        [[ "$1" == "$f" ]] && return 0
    done
    return 1
}

detect_qdbus() {
    local qcand
    for qcand in qdbus-qt6 qdbus6 /usr/lib/qt6/bin/qdbus /usr/lib64/qt6/bin/qdbus /usr/lib/qt6/bin/qdbus6 qdbus; do
        if [[ "$qcand" == /* ]]; then
            if [[ -x "$qcand" ]]; then
                QDBUS_BIN="$qcand"
                return 0
            fi
        elif command -v "$qcand" >/dev/null 2>&1; then
            QDBUS_BIN="$qcand"
            return 0
        fi
    done
    return 0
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

# Remove Win12 widgets. A panel holding the Win12 Start Menu was created by the Win12 layout,
# so it is replaced by KDE's stock default panel, leaving the user with an app launcher.
remove_win12_widgets() {
    local js='var hadStart = false;
panels().forEach(function(p) {
    var ws = p.widgets();
    var hasStart = ws.some(function(w) { return w.type === "com.win12.startmenu"; });
    if (hasStart) { hadStart = true; p.remove(); return; }
    ws.forEach(function(w) { if (w.type && w.type.indexOf("com.win12.") === 0) { w.remove(); } });
});
desktops().forEach(function(d) {
    d.widgets().forEach(function(w) { if (w.type && w.type.indexOf("com.win12.") === 0) { w.remove(); } });
});
if (hadStart) { loadTemplate("org.kde.plasma.desktop.defaultPanel"); }'
    plasma_eval_js "$js"
}

# plasma-apply-* tools need the running Wayland/X11 session; from a TTY or SSH they abort.
has_gui_session() {
    [[ -n "${WAYLAND_DISPLAY:-}" || -n "${DISPLAY:-}" ]]
}

plasmashell_running() {
    pgrep -u "$(id -u)" -x plasmashell >/dev/null 2>&1
}

stop_plasmashell() {
    plasmashell_running || return 0
    if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet plasma-plasmashell.service 2>/dev/null; then
        systemctl --user stop plasma-plasmashell.service || true
        PLASMA_STOPPED_VIA="systemd"
    else
        if command -v kquitapp6 >/dev/null 2>&1; then
            kquitapp6 plasmashell >/dev/null 2>&1 || true
        elif [[ -n "$QDBUS_BIN" ]]; then
            "$QDBUS_BIN" org.kde.plasmashell /MainApplication quit >/dev/null 2>&1 || true
        fi
        PLASMA_STOPPED_VIA="direct"
    fi
    local tries=0
    while (( tries < 30 )); do
        plasmashell_running || return 0
        sleep 0.5
        tries=$((tries + 1))
    done
    pkill -u "$(id -u)" -x plasmashell >/dev/null 2>&1 || true
    sleep 1
}

start_plasmashell() {
    case "$PLASMA_STOPPED_VIA" in
        systemd)
            systemctl --user start plasma-plasmashell.service || true
            ;;
        direct)
            if command -v kstart >/dev/null 2>&1; then
                kstart plasmashell >/dev/null 2>&1 || (setsid plasmashell >/dev/null 2>&1 &)
            elif command -v plasmashell >/dev/null 2>&1; then
                (setsid plasmashell >/dev/null 2>&1 &)
            fi
            ;;
    esac
    return 0
}

# Read a key as the system default (distro /etc/xdg cascade), ignoring the user's own file
# and Plasma's ~/.config/kdedefaults layer, which may still name Win12 packages.
system_default() {
    local file="$1" group="$2" key="$3" tmp dirs="" d
    local -a cfg_dirs=()
    command -v kreadconfig6 >/dev/null 2>&1 || return 0
    tmp="$(mktemp -d)"
    IFS=':' read -r -a cfg_dirs <<< "${XDG_CONFIG_DIRS:-/etc/xdg}"
    for d in "${cfg_dirs[@]}"; do
        [[ -z "$d" || "$d" == *kdedefaults* ]] && continue
        dirs="${dirs:+$dirs:}$d"
    done
    XDG_CONFIG_HOME="$tmp" XDG_CONFIG_DIRS="${dirs:-/etc/xdg}" \
        kreadconfig6 --file "$file" --group "$group" --key "$key" 2>/dev/null || true
    rm -rf "$tmp"
}

# The value a setting will have once the snapshot is restored.
restored_value() {
    local file="$1" group="$2" key="$3" fallback="$4" val=""
    if [[ -f "$BACKUP_DIR/conf/$file" ]] && grep -qx "RESTORE:conf:$file" "$MANIFEST"; then
        val="$(kreadconfig6 --file "$BACKUP_DIR/conf/$file" --group "$group" --key "$key" 2>/dev/null || true)"
    fi
    [[ -n "$val" ]] || val="$(system_default "$file" "$group" "$key")"
    [[ -n "$val" ]] || val="$fallback"
    printf '%s' "$val"
}

find_changeicons() {
    local c
    for c in /usr/libexec/plasma-changeicons /usr/lib/plasma-changeicons /usr/lib/*-linux-gnu/libexec/plasma-changeicons \
             /usr/lib64/libexec/plasma-changeicons /run/current-system/sw/libexec/plasma-changeicons; do
        if [[ -x "$c" ]]; then
            printf '%s' "$c"
            return 0
        fi
    done
    return 0
}

# Switch the running session to the restored look (Plasma style, colors, icons, cursor) before
# the snapshot files are copied back, so nothing keeps using the deleted Win12 assets.
apply_restored_look_live() {
    command -v kreadconfig6 >/dev/null 2>&1 || return 0
    has_gui_session || return 0
    local plasma_theme scheme icons cursor changeicons
    plasma_theme="$(restored_value plasmarc Theme name default)"
    scheme="$(restored_value kdeglobals General ColorScheme BreezeLight)"
    icons="$(restored_value kdeglobals Icons Theme breeze)"
    cursor="$(restored_value kcminputrc Mouse cursorTheme breeze_cursors)"

    if command -v plasma-apply-desktoptheme >/dev/null 2>&1; then
        plasma-apply-desktoptheme "$plasma_theme" >/dev/null 2>&1 || plasma-apply-desktoptheme default >/dev/null 2>&1 || true
    fi
    if command -v plasma-apply-colorscheme >/dev/null 2>&1; then
        plasma-apply-colorscheme "$scheme" >/dev/null 2>&1 || plasma-apply-colorscheme BreezeLight >/dev/null 2>&1 || true
    fi
    if command -v plasma-apply-cursortheme >/dev/null 2>&1; then
        plasma-apply-cursortheme "$cursor" >/dev/null 2>&1 || true
    fi
    changeicons="$(find_changeicons)"
    if [[ -n "$changeicons" ]]; then
        "$changeicons" "$icons" >/dev/null 2>&1 || true
    fi
}

restore_snapshot() {
    local action kind rel_path target_base
    while IFS=: read -r action kind rel_path; do
        [[ -z "${action:-}" || -z "${kind:-}" || -z "${rel_path:-}" ]] && continue
        if [[ "$kind" == "conf" ]] && is_layout_file "$rel_path" && [[ "$DO_LAYOUT_RESTORE" != true ]]; then
            continue
        fi
        target_base="$CONF_DIR"
        [[ "$kind" == "data" ]] && target_base="$DATA_DIR"
        if [[ "$action" == "RESTORE" && -f "$BACKUP_DIR/$kind/$rel_path" ]]; then
            mkdir -p "$(dirname "$target_base/$rel_path")"
            cp -a "$BACKUP_DIR/$kind/$rel_path" "$target_base/$rel_path"
        elif [[ "$action" == "CREATED" ]]; then
            rm -f "$target_base/$rel_path"
        fi
    done < "$MANIFEST"
}

# Plasma reads ~/.config/kdedefaults as a fallback layer. If it still names the deleted
# Win12 Global Theme (for example after an install made by an older version that did not
# snapshot it), drop the files that plasma-apply-lookandfeel generated there.
clean_stale_kdedefaults() {
    local pkg_file="$CONF_DIR/kdedefaults/package" f
    [[ -f "$pkg_file" ]] || return 0
    if grep -q "com.win12.dark.desktop" "$pkg_file"; then
        for f in "${LNF_DEFAULT_FILES[@]}"; do
            rm -f "$CONF_DIR/kdedefaults/$f"
        done
    fi
}

reset_app_configs_to_defaults() {
    command -v kwriteconfig6 >/dev/null 2>&1 || return 0

    # Revert Dolphin settings written by install.sh back to stock KDE defaults
    kwriteconfig6 --file dolphinrc --group MainWindow --key MenuBar --delete
    kwriteconfig6 --file dolphinrc --group MainWindow --key State --delete
    local key
    for key in EditableUrl ShowFullPath ShowStatusBar ShowZoomSlider ShowSpaceInfo GlobalViewProps; do
        kwriteconfig6 --file dolphinrc --group General --key "$key" --delete
    done
    for key in IconSize PreviewSize ExpandableFolders UseSystemFont Font; do
        kwriteconfig6 --file dolphinrc --group DetailsMode --key "$key" --delete
    done
    for key in IconSize PreviewSize UseSystemFont Font; do
        kwriteconfig6 --file dolphinrc --group IconsMode --key "$key" --delete
    done
    kwriteconfig6 --file dolphinrc --group PlacesPanel --key IconSize --delete
    kwriteconfig6 --file dolphinrc --group InformationPanel --key previewsShown --delete
    kwriteconfig6 --file dolphinrc --group InformationPanel --key dateFormat --delete

    for key in rating "kfileitem#rating" userComment "kfileitem#comment" "kfileitem#accessed" \
               "kfileitem#created" "kfileitem#owner" "kfileitem#group" "kfileitem#permissions" \
               "kfileitem#hiddenItems" lineCount tags "kfileitem#tags" \
               "kfileitem#type" "kfileitem#size" "kfileitem#modified"; do
        kwriteconfig6 --file baloofileinformationrc --group Show --key "$key" --delete
    done

    if [[ -f "$DATA_DIR/dolphin/view_properties/global/.directory" ]]; then
        kwriteconfig6 --file "$DATA_DIR/dolphin/view_properties/global/.directory" --group Dolphin --key ViewMode --delete
    fi

    kwriteconfig6 --file konsolerc --group MainWindow --key MenuBar --delete
    kwriteconfig6 --file plasmanotifyrc --group Notifications --key PopupPosition --delete

    # KWin blur strengths, the legacy script switch, and the Win12 titlebar font
    kwriteconfig6 --file kwinrc --group Effect-blur --key BlurStrength --delete
    kwriteconfig6 --file kwinrc --group Effect-blur --key NoiseStrength --delete
    kwriteconfig6 --file kwinrc --group Plugins --key win12-island-morphEnabled --delete
    if [[ "$(kreadconfig6 --file kdeglobals --group WM --key activeFont 2>/dev/null || true)" == "Noto Sans,11,-1,5,500,0,0,0,0,0" ]]; then
        kwriteconfig6 --file kdeglobals --group WM --key activeFont --delete
    fi

    # Remove Win12-generated GTK CSS if no pre-Win12 backup was restored
    local gtk_css
    for gtk_css in "$CONF_DIR/gtk-3.0/gtk.css" "$CONF_DIR/gtk-4.0/gtk.css"; do
        if [[ -f "$gtk_css" ]] && grep -qE "Dark (Mica|frosted) tokens for Bazzite Flatpak & GTK apps" "$gtk_css"; then
            rm -f "$gtk_css"
        fi
    done
}

fallback_active_win12_theme() {
    command -v kreadconfig6 >/dev/null 2>&1 || return 0
    local deco plasma scheme icons style kv_theme splash lnf_default=""
    deco="$(kreadconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme 2>/dev/null || true)"
    plasma="$(kreadconfig6 --file plasmarc --group Theme --key name 2>/dev/null || true)"
    scheme="$(kreadconfig6 --file kdeglobals --group General --key ColorScheme 2>/dev/null || true)"
    icons="$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null || true)"
    style="$(kreadconfig6 --file kdeglobals --group KDE --key widgetStyle 2>/dev/null || true)"
    splash="$(kreadconfig6 --file ksplashrc --group KSplash --key Theme 2>/dev/null || true)"
    if [[ -f "$CONF_DIR/kdedefaults/package" ]]; then
        lnf_default="$(tr -d '[:space:]' < "$CONF_DIR/kdedefaults/package")"
    fi
    kv_theme=""
    if [[ -f "$CONF_DIR/Kvantum/kvantum.kvconfig" ]]; then
        kv_theme="$(kreadconfig6 --file "$CONF_DIR/Kvantum/kvantum.kvconfig" --group General --key theme 2>/dev/null || true)"
    fi

    if [[ "$kv_theme" == "Win12Dark" ]]; then
        rm -f "$CONF_DIR/Kvantum/kvantum.kvconfig"
    fi

    if [[ "$deco" == "kwin4_decoration_qml_win12dark" \
       || "$plasma" == Win12-Adaptive* \
       || "$scheme" == Win12* \
       || "$icons" == "Win12-Fluent-Dark" \
       || "$splash" == "com.win12.dark.desktop" \
       || "$lnf_default" == "com.win12.dark.desktop" \
       || ( "$style" == kvantum* && "$kv_theme" == "Win12Dark" ) ]]; then
        if has_gui_session && command -v plasma-apply-lookandfeel >/dev/null 2>&1; then
            plasma-apply-lookandfeel -a org.kde.breezedark.desktop >/dev/null 2>&1 || true
        elif command -v kwriteconfig6 >/dev/null 2>&1; then
            # No running session to apply a Global Theme to: drop the Win12 values so the
            # distro defaults take over at the next login.
            kwriteconfig6 --file kdeglobals --group General --key ColorScheme --delete
            kwriteconfig6 --file kdeglobals --group Icons --key Theme --delete
            kwriteconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage --delete
            kwriteconfig6 --file plasmarc --group Theme --key name --delete
        fi
        if command -v kwriteconfig6 >/dev/null 2>&1; then
            kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
            kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
            if [[ "$style" == kvantum* ]]; then
                kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle Breeze
            fi
            if [[ "$(kreadconfig6 --file ksplashrc --group KSplash --key Theme 2>/dev/null || true)" == "com.win12.dark.desktop" ]]; then
                kwriteconfig6 --file ksplashrc --group KSplash --key Theme --delete
            fi
        fi
    fi
    clean_stale_kdedefaults
}

remove_theme_files() {
    rm -f \
        "$DATA_DIR/color-schemes/Win12Dark.colors" \
        "$DATA_DIR/color-schemes/Win12Midnight.colors" \
        "$DATA_DIR/color-schemes/Win12Plum.colors" \
        "$DATA_DIR/color-schemes/Win12Adaptive.colors" \
        "$CACHE_DIR/icon-cache.kcache" \
        "$CACHE_DIR/plasma_theme_Win12"*".kcache" 2>/dev/null || true

    rm -rf \
        "$DATA_DIR/plasma/desktoptheme/Win12-Adaptive" \
        "$DATA_DIR/plasma/desktoptheme/Win12-Adaptive-Glass" \
        "$DATA_DIR/plasma/desktoptheme/Win12-Adaptive-Islands" \
        "$DATA_DIR/plasma/look-and-feel/com.win12.dark.desktop" \
        "$DATA_DIR/plasma/layout-templates/com.win12.layout.singlebar" \
        "$DATA_DIR/plasma/layout-templates/com.win12.layout.minimal" \
        "$DATA_DIR/plasma/layout-templates/com.win12.layout.islands" \
        "$DATA_DIR/plasma/plasmoids/com.win12.startmenu" \
        "$DATA_DIR/plasma/plasmoids/com.win12.searchpill" \
        "$DATA_DIR/plasma/plasmoids/com.win12.taskview" \
        "$DATA_DIR/plasma/plasmoids/com.win12.showdesktop" \
        "$DATA_DIR/plasma/plasmoids/com.win12.dropzone" \
        "$DATA_DIR/plasma/plasmoids/com.win12.island.clock" \
        "$DATA_DIR/plasma/plasmoids/com.win12.island.dock" \
        "$DATA_DIR/plasma/plasmoids/com.win12.island.quicksettings" \
        "$DATA_DIR/aurorae/themes/Win12-Dark" \
        "$DATA_DIR/kwin/decorations/kwin4_decoration_qml_win12dark" \
        "$DATA_DIR/kwin/scripts/win12-island-morph" \
        "$DATA_DIR/icons/Win12-Fluent-Dark" \
        "$DATA_DIR/wallpapers/Win12-Midnight-Ribbon" \
        "$CONF_DIR/win12-dolphin.qss" \
        "$CONF_DIR/Kvantum/Win12Dark"

    # Dolphin overrides are removed only when they are the ones install.sh wrote. Copies that
    # existed before the install come back from the snapshot afterwards.
    local f
    for f in "$DATA_DIR/applications/org.kde.dolphin.desktop" "$DATA_DIR/dbus-1/services/org.kde.dolphin.FileManager1.service"; do
        if [[ -f "$f" ]] && grep -q "win12-dolphin.qss" "$f"; then
            rm -f "$f"
        fi
    done
    # Dolphin rewrites this file (dropping our comment) when its own version is newer, so
    # recognise the Win12 toolbar by its distinctive single-row action set as well.
    f="$DATA_DIR/kxmlgui5/dolphin/dolphinui.rc"
    if [[ -f "$f" ]]; then
        if grep -q "Single-row navigation, address bar, and primary controls" "$f" \
            || { grep -q 'noMerge="1"' "$f" && grep -q 'Action name="url_navigators"' "$f" \
                 && grep -q 'Action name="show_information_panel"' "$f" && grep -q 'Action name="hamburger_menu"' "$f"; }; then
            rm -f "$f"
        fi
    fi
}

remove_empty_dirs() {
    local d
    for d in \
        "$CONF_DIR/Kvantum" "$CONF_DIR/gtk-3.0" "$CONF_DIR/gtk-4.0" "$CONF_DIR/kdedefaults" \
        "$DATA_DIR/kxmlgui5/dolphin" "$DATA_DIR/kxmlgui5" "$DATA_DIR/dbus-1/services" "$DATA_DIR/dbus-1" \
        "$DATA_DIR/plasma/plasmoids" "$DATA_DIR/plasma/layout-templates" "$DATA_DIR/plasma/look-and-feel" \
        "$DATA_DIR/plasma/desktoptheme" "$DATA_DIR/kwin/decorations" "$DATA_DIR/kwin/scripts" "$DATA_DIR/kwin" \
        "$DATA_DIR/plasma" "$DATA_DIR/aurorae/themes" "$DATA_DIR/aurorae" "$DATA_DIR/wallpapers" \
        "$DATA_DIR/color-schemes" "$DATA_DIR/icons"; do
        if [[ -d "$d" ]]; then
            rmdir "$d" 2>/dev/null || true
        fi
    done
}

reload_desktop_services() {
    local apps="$DATA_DIR/applications"
    if [[ -d "$apps" ]] && ! compgen -G "$apps/*.desktop" >/dev/null; then
        # Only the cache that update-desktop-database generated is left: drop it with the folder.
        rm -f "$apps/mimeinfo.cache"
        rmdir "$apps" 2>/dev/null || true
    elif command -v update-desktop-database >/dev/null 2>&1 && [[ -d "$apps" ]]; then
        update-desktop-database "$apps" >/dev/null 2>&1 || true
    fi
    if command -v kbuildsycoca6 >/dev/null 2>&1; then
        kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
    fi

    if [[ -n "$QDBUS_BIN" ]]; then
        "$QDBUS_BIN" org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
        "$QDBUS_BIN" org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect blur >/dev/null 2>&1 || true
        "$QDBUS_BIN" org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect contrast >/dev/null 2>&1 || true
    elif command -v dbus-send >/dev/null 2>&1; then
        dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true
        dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect string:blur >/dev/null 2>&1 || true
        dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect string:contrast >/dev/null 2>&1 || true
    fi
    if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
        systemctl --user try-restart plasma-xdg-desktop-portal-kde.service >/dev/null 2>&1 || true
    fi
}

main() {
    echo "==> Removing Midnight Glass Theme Suite from user directories..."
    detect_qdbus

    if [[ "$RESTORE_CONFIGS" == true && -f "$MANIFEST" ]] && ! backup_is_win12_tainted; then
        DO_RESTORE=true
    fi
    if [[ "$DO_RESTORE" == true && "$RESTORE_LAYOUT" == true ]] && manifest_has_conf plasma-org.kde.plasma.desktop-appletsrc; then
        DO_LAYOUT_RESTORE=true
    fi

    if [[ "$DO_LAYOUT_RESTORE" != true ]]; then
        echo "==> Removing Midnight Glass widgets from Plasma panels and desktops..."
        remove_win12_widgets
    fi

    # Stop running Dolphin instances/daemons first so they don't keep win12-dolphin.qss
    # loaded in memory or overwrite dolphinrc when exiting.
    pkill -u "$(id -u)" -x dolphin >/dev/null 2>&1 || true

    if [[ "$DO_RESTORE" == true ]]; then
        echo "==> Switching the session back to your previous look..."
        apply_restored_look_live
    else
        echo "==> Resetting Midnight Glass app settings to KDE defaults and switching to Breeze Dark..."
        reset_app_configs_to_defaults
        # Ensure no active KDE/KWin/Plasma/Kvantum setting still points to Win12 assets we delete
        fallback_active_win12_theme
    fi

    if [[ "$DO_LAYOUT_RESTORE" == true ]]; then
        if plasmashell_running; then
            echo "==> Restoring your previous panel layout (Plasma restarts briefly)..."
        else
            echo "==> Restoring your previous panel layout..."
        fi
        stop_plasmashell
    fi

    remove_theme_files

    if [[ "$DO_RESTORE" == true ]]; then
        echo "==> Restoring pre-install user configuration snapshot..."
        restore_snapshot
        clean_stale_kdedefaults
    fi

    rm -rf "$SUPPORT_DIR"
    remove_empty_dirs
    start_plasmashell
    reload_desktop_services

    if [[ "$DO_LAYOUT_RESTORE" == true ]]; then
        echo "==> Uninstalled cleanly. Your previous settings and panel layout have been restored."
    elif [[ "$DO_RESTORE" == true ]]; then
        echo "==> Uninstalled cleanly. Your previous settings have been restored and your current panels were kept."
    else
        echo "==> Uninstalled cleanly. KDE's Breeze look and default panel replace the Midnight Glass theme and taskbar."
    fi
}

main
