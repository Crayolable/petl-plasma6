#!/usr/bin/env bash
# Translation helper for the Midnight Glass Dark widgets.
#
#   ./scripts/translations.sh extract     Update po/<domain>.pot templates from the QML sources
#   ./scripts/translations.sh init <lang> Start po/<lang>/<domain>.po files for a new language (e.g. de, pt_BR)
#   ./scripts/translations.sh merge       Merge new template strings into every existing .po file
#   ./scripts/translations.sh build       Compile every .po file into the widget packages
#
# Needs GNU gettext (xgettext, msgmerge, msginit, msgfmt). Only translators and
# maintainers need it: "build" writes compiled .mo files into each widget's
# contents/locale/ folder, which ship with the theme, so people installing the
# theme do not need gettext.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PO_DIR="$ROOT_DIR/po"
PLASMOID_DIR="$ROOT_DIR/plasma/plasmoids"

need() {
    command -v "$1" >/dev/null 2>&1 || { echo "Error: '$1' was not found. Install GNU gettext." >&2; exit 1; }
}

# Each widget id maps to the translation domain Plasma uses for it.
widgets() {
    local dir
    for dir in "$PLASMOID_DIR"/*/; do
        [[ -f "$dir/metadata.json" ]] && basename "$dir"
    done
}

extract() {
    need xgettext
    mkdir -p "$PO_DIR"
    local id domain files
    for id in $(widgets); do
        domain="plasma_applet_$id"
        mapfile -t files < <(cd "$PLASMOID_DIR/$id" && find contents -name '*.qml' -o -name '*.js' | sort)
        [[ ${#files[@]} -gt 0 ]] || continue
        (cd "$PLASMOID_DIR/$id" && xgettext --from-code=UTF-8 -C --kde \
            -ci18n -ki18n:1 -ki18nc:1c,2 -ki18np:1,2 -ki18ncp:1c,2,3 \
            -kxi18n:1 -kxi18nc:1c,2 -kxi18np:1,2 -kxi18ncp:1c,2,3 \
            --package-name="$id" \
            -o "$PO_DIR/$domain.pot.new" "${files[@]}")
        if [[ -f "$PO_DIR/$domain.pot.new" ]]; then
            mv "$PO_DIR/$domain.pot.new" "$PO_DIR/$domain.pot"
            echo "==> $PO_DIR/$domain.pot"
        fi
    done
}

init_lang() {
    local lang="${1:?usage: $0 init <lang>}"
    need msginit
    [[ "$lang" =~ ^[a-z]{2,3}(_[A-Z]{2})?(@[a-z]+)?$ ]] || { echo "Error: '$lang' is not a locale code like de or pt_BR." >&2; exit 1; }
    mkdir -p "$PO_DIR/$lang"
    local pot domain
    for pot in "$PO_DIR"/*.pot; do
        [[ -e "$pot" ]] || { echo "Error: no templates yet. Run '$0 extract' first." >&2; exit 1; }
        domain="$(basename "$pot" .pot)"
        if [[ -f "$PO_DIR/$lang/$domain.po" ]]; then
            echo "    $PO_DIR/$lang/$domain.po already exists, skipped"
        else
            msginit --no-translator --locale="$lang" -i "$pot" -o "$PO_DIR/$lang/$domain.po"
        fi
    done
}

merge() {
    need msgmerge
    local po domain
    for po in "$PO_DIR"/*/*.po; do
        [[ -e "$po" ]] || continue
        domain="$(basename "$po" .po)"
        [[ -f "$PO_DIR/$domain.pot" ]] || continue
        msgmerge --quiet --update --backup=none "$po" "$PO_DIR/$domain.pot"
        echo "==> merged $po"
    done
}

build() {
    need msgfmt
    local po lang domain id out
    # Start clean so translations removed from po/ do not linger in the packages.
    for id in $(widgets); do
        rm -rf "${PLASMOID_DIR:?}/${id:?}/contents/locale"
    done
    for po in "$PO_DIR"/*/*.po; do
        [[ -e "$po" ]] || continue
        lang="$(basename "$(dirname "$po")")"
        domain="$(basename "$po" .po)"
        id="${domain#plasma_applet_}"
        [[ -d "$PLASMOID_DIR/$id" ]] || { echo "    skipped $po (no widget $id)"; continue; }
        out="$PLASMOID_DIR/$id/contents/locale/$lang/LC_MESSAGES"
        mkdir -p "$out"
        msgfmt --check -o "$out/$domain.mo" "$po"
        echo "==> $out/$domain.mo"
    done
}

case "${1:-}" in
    extract) extract ;;
    init) init_lang "${2:-}" ;;
    merge) merge ;;
    build) build ;;
    *) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
