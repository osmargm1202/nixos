#!/usr/bin/env bash
set -eo pipefail

bin="$(dirname "$(readlink -f "$0")")"
export BIN_DIR="$bin" LIB_DIR="$bin/../lib" SHARE_DIR="$bin/../share"
export PATH="$LIB_DIR/hyde:$BIN_DIR:$PATH"
export HYDE_SHELL_INIT=1
export ORGM_HYDE_ROFI="$ORGM_HYDE_STATE/rofi"
export XDG_CONFIG_HOME="$ORGM_HYDE_STATE/config"
export XDG_DATA_HOME="$ORGM_HYDE_STATE/data"
export XDG_CACHE_HOME="$ORGM_HYDE_STATE/cache"
export XDG_STATE_HOME="$ORGM_HYDE_STATE/native-state"
export CLIPHIST_DB_PATH="${CLIPHIST_DB_PATH:-$ORGM_HYDE_HOST_CACHE/cliphist/db}"
export ROFI_CLIPHIST_STYLE="$ORGM_HYDE_ROFI/clipboard.rasi"
export ROFI_WALLPAPER_STYLE="$ORGM_HYDE_ROFI/selector.rasi"
export SCREENSHOT_ANNOTATION_TOOL=swappy
export SCREENSHOT_ANNOTATION_ENABLED=true

# HyDE's loader supports both Arch and NixOS. It uses unset variables and
# intentionally unsuccessful probes while initializing its optional features.
set +e
source "$LIB_DIR/hyde/globalcontrol.sh"
set -e

make_thumbnail() {
    local image="$1" thumb="$thmbDir/$2.sqre" temporary
    [[ -r "$image" && ! -s "$thumb" ]] || return 0
    temporary="$(mktemp "$thmbDir/.preview.XXXXXX")"
    if magick "${image}[0]" -thumbnail '360x360^' -gravity center -extent 360x360 "png:$temporary"; then
        mv -f -- "$temporary" "$thumb"
    else
        unlink "$temporary"
    fi
}

case "$1" in
    clipboard) exec "$LIB_DIR/hyde/cliphist.sh" --copy ;;
    screenshot) exec "$LIB_DIR/hyde/screenshot.sh" snip ;;
    import)
        export HOME="$ORGM_HYDE_STATE/home"
        shift
        exec python3 "$LIB_DIR/hyde/theme.import.py" "$@"
        ;;
    themes)
        get_themes
        mkdir -p "$thmbDir"
        for image in "${thmWall[@]}"; do
            [[ -r "$image" ]] || continue
            make_thumbnail "$image" "$(set_hash "$image")"
        done
        exec "$LIB_DIR/hyde/theme.select.sh"
        ;;
    wallpaper)
        set +e
        source "$LIB_DIR/hyde/wallpaper/core.sh"
        source "$LIB_DIR/hyde/wallpaper/select.sh"
        wallSet="$HYDE_THEME_DIR/wall.set"
        mkdir -p "$thmbDir"
        get_hashmap "$HYDE_THEME_DIR/wallpapers" --skipstrays
        for n in "${!wallList[@]}"; do
            make_thumbnail "${wallList[n]}" "${wallHash[n]}"
        done
        Wall_Select
        if [[ -n "$selected_wallpaper_path" ]]; then
            exec orgm-hyde select-wallpaper "$selected_wallpaper_path"
        fi
        ;;
esac
