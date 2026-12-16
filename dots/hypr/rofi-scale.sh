#!/usr/bin/env bash

# Rofi menu for system UI scale (Hyprland monitor scale)
# The chosen value is persisted to ~/.config/hypr/ui-scale.conf, which is
# sourced by hyprland.conf before the monitor definitions.

STATE_FILE="$HOME/.config/hypr/ui-scale.conf"
DEFAULT_SCALE="1.00"

CURRENT=$(sed -n 's/^[[:space:]]*\$uiScale[[:space:]]*=[[:space:]]*//p' "$STATE_FILE" 2>/dev/null | tail -1)
if ! [[ "$CURRENT" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    CURRENT="$DEFAULT_SCALE"
fi
CURRENT_FMT=$(LC_ALL=C awk -v s="$CURRENT" 'BEGIN { printf "%.2f", s }')

mark() {
    local value="$1"
    if [ "$value" = "$CURRENT_FMT" ]; then
        echo "$value (current)"
    else
        echo "$value"
    fi
}

apply_scale() {
    local value="$1"
    mkdir -p "$(dirname "$STATE_FILE")"
    if ! printf '$uiScale = %s\n' "$value" > "$STATE_FILE.tmp"; then
        rm -f "$STATE_FILE.tmp"
        notify-send "UI Scale" "Could not write $STATE_FILE"
        exit 1
    fi
    mv "$STATE_FILE.tmp" "$STATE_FILE"

    if hyprctl reload >/dev/null 2>&1; then
        notify-send "UI Scale" "Set to ${value}x"
    else
        notify-send "UI Scale" "Saved ${value}x, but hyprctl reload failed"
    fi
}

show_menu() {
    printf '%s\n' \
        "$(mark "$DEFAULT_SCALE")" \
        "$(mark "1.10")" \
        "$(mark "1.25")" \
        "$(mark "1.50")" \
        "$(mark "1.75")" \
        "$(mark "2.00")" \
        "Custom..."
}

selected=$(show_menu | rofi -dmenu -p "  System UI Scale" -theme-str 'window {width: 25%;}')

case "$selected" in
    "")
        exit 0
        ;;
    "Custom...")
        value=$(LC_ALL=C rofi -dmenu -p "  Scale (0.80 - 3.00)" -theme-str 'window {width: 25%;}' -filter "" <<< "")
        value="${value// /}"
        if [[ ! "$value" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
            [ -n "$value" ] && notify-send "UI Scale" "Invalid scale: $value"
            exit 0
        fi
        if ! LC_ALL=C awk -v s="$value" 'BEGIN { exit !(s >= 0.80 && s <= 3.00) }'; then
            notify-send "UI Scale" "Scale must be between 0.80 and 3.00"
            exit 0
        fi
        value=$(LC_ALL=C awk -v s="$value" 'BEGIN { printf "%.2f", s }')
        apply_scale "$value"
        ;;
    "Default"*)
        apply_scale "$DEFAULT_SCALE"
        ;;
    "1.10"*|"1.25"*|"1.50"*|"1.75"*|"2.00"*)
        apply_scale "${selected%% *}"
        ;;
esac
