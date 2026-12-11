#!/usr/bin/env bash
# Network manager menu for NetworkManager (Wi-Fi + wired/USB tethering).
#
# Why this exists instead of nm-applet / nm-connection-editor:
#   * works on Hyprland (rofi), one keypress away
#   * lists every visible Wi-Fi network with signal strength and lets you
#     connect (password prompt), disconnect or forget
#   * lists the *connection profiles* for wired/USB-tethered links, not just
#     raw devices, so a plugged-in phone (USB tethering) can be picked even
#     though it shows up as an "ethernet" device
#
# Notes on USB tethering (Android/Samsung):
#   * the tether link appears as a normal ethernet device (enp0s20f0u4, ...)
#     whose name changes every time you re-plug it, so profiles must NOT be
#     bound to a fixed interface name
#   * Android's built-in DHCP server ignores requests that carry a DUID
#     client-id, which makes NetworkManager hang in "getting IP
#     configuration"; the profiles created here use `ipv4.dhcp-client-id ll`
#     (no client id) which works with phones
#
# Usage: netmanager.sh

set -u

# ---------------------------------------------------------------- helpers ---

notify() {
    notify-send -a "Network Manager" "$1" "${2:-}" 2>/dev/null
}

# Active connection profile of a device (empty when not connected).
device_profile() {
    nmcli -t -f GENERAL.CONNECTION device show "$1" 2>/dev/null | cut -d: -f2-
}

# Human readable state of a device: connected / connecting / disconnected / ...
device_state() {
    nmcli -t -f GENERAL.STATE device show "$1" 2>/dev/null | cut -d: -f2-
}

wifi_device() {
    nmcli -t -f DEVICE,TYPE device status 2>/dev/null \
        | awk -F: '$2 == "wifi" { print $1; exit }'
}

ethernet_devices() {
    nmcli -t -f DEVICE,TYPE device status 2>/dev/null \
        | awk -F: '$2 == "ethernet" { print $1 }'
}

# Show an error inside a rofi popup and as a notification.
show_error() {
    local title="$1" body="$2"
    notify "Error" "$title"
    printf '%s\n' "$title" "$body" | rofi -dmenu -p "$title" -lines 4 >/dev/null
}

# ------------------------------------------------------------------- wifi ---

wifi_menu() {
    local dev
    dev=$(wifi_device)
    if [[ -z "$dev" ]]; then
        show_error "No Wi-Fi device found" "NetworkManager does not see a wireless interface."
        return
    fi

    local list="" active="" ssid signal security inuse
    while IFS=: read -r inuse signal security ssid; do
        [[ -z "$ssid" ]] && continue
        local label
        if [[ "$inuse" == "*" ]]; then
            label="  $ssid  ($signal%)"
            active="$ssid"
        else
            label="󰤨  $ssid  ($signal%)"
        fi
        list+="$label"$'\n'
    done < <(nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan yes 2>/dev/null)

    local chosen
    chosen=$(printf '%s' "$list" | rofi -dmenu -i -p "Wi-Fi networks" -selected-row 0)
    [[ -z "$chosen" ]] && return

    # Recover the plain SSID from the decorated label.
    local target
    target=$(printf '%s' "$chosen" | sed -E 's/^[^[:alnum:]]*//; s/[[:space:]]+\([0-9]+%\)$//')

    local saved
    saved=$(nmcli -t -f NAME connection show | grep -Fx "$target")

    local action
    if [[ -n "$active" && "$target" == "$active" ]]; then
        action=$(printf '%s\n' "  Disconnect" "  Forget network" \
            | rofi -dmenu -i -p "$target")
        case "$action" in
            *"Disconnect"*)
                nmcli device disconnect "$dev" >/dev/null 2>&1 \
                    && notify "Disconnected" "You are off $target."
                ;;
            *"Forget network"*)
                if [[ -n "$saved" ]]; then
                    nmcli connection delete id "$target" >/dev/null 2>&1 \
                        && notify "Forgotten" "$target was removed."
                fi
                ;;
        esac
        return
    fi

    if [[ -n "$saved" ]]; then
        local out
        out=$(nmcli -w 40 connection up id "$target" 2>&1)
        if [[ $? -eq 0 ]]; then
            notify "Connected" "You are now on $target."
        else
            show_error "Could not connect to $target" "$out"
        fi
        return
    fi

    # Unknown network: ask for the password.
    local password
    password=$(rofi -dmenu -p "Password for $target" -password 2>/dev/null)
    [[ -z "$password" ]] && return

    local out
    out=$(nmcli -w 40 device wifi connect "$target" password "$password" ifname "$dev" 2>&1)
    if [[ $? -eq 0 ]]; then
        notify "Connected" "You are now on $target."
    else
        show_error "Could not connect to $target" "$out"
    fi
}

# ----------------------------------------------------------------- wired ---

# Every ethernet connection profile, plus ethernet devices that have none.
declare -A WDEV=() WBOUND=()

wired_entries() {
    local -a lines=()
    local name type device state bound label

    while IFS=: read -r name type device state; do
        [[ "$type" == "802-3-ethernet" ]] || continue
        bound=$(nmcli -g connection.interface-name con show "$name" 2>/dev/null)
        WDEV["$name"]="$device"
        WBOUND["$name"]="$bound"
        if [[ "$state" == "activated" ]]; then
            label="󰈀  $name  (in use on $device)"
        elif [[ -n "$bound" ]]; then
            label="󰈀  $name  (not connected - pinned to $bound)"
        else
            label="󰈀  $name  (not connected)"
        fi
        lines+=("$(printf '%s\t%s' "$name" "$label")")
    done < <(nmcli -t -f NAME,TYPE,DEVICE,STATE connection show 2>/dev/null)

    # Ethernet devices that no profile covers yet.
    local dev p covered
    while read -r dev; do
        [[ -z "$dev" ]] && continue
        covered=0
        for p in "${!WBOUND[@]}"; do
            if [[ "${WDEV[$p]}" == "$dev" || "${WBOUND[$p]}" == "$dev" ]]; then
                covered=1
                break
            fi
        done
        (( covered )) || lines+=("$(printf '@%s\t%s' "$dev" "󰈀  $dev  (no profile yet)")")
    done < <(ethernet_devices)

    ((${#lines[@]})) && printf '%s\n' "${lines[@]}"
}

wired_menu() {
    local entries
    entries=$(wired_entries)
    if [[ -z "$entries" ]]; then
        show_error "No wired connections" "Plug in a cable or a USB tethering cable and try again."
        return
    fi

    local chosen key
    chosen=$(printf '%s\n' "$entries" | cut -f2- | rofi -dmenu -i -p "Wired connections")
    [[ -z "$chosen" ]] && return
    key=$(printf '%s\n' "$entries" | grep -F -- "$chosen" | head -1 | cut -f1)

    if [[ "$key" == @* ]]; then
        local dev="${key#@}"
        local action
        action=$(printf '%s\n' "  Create DHCP profile and connect" "Cancel" \
            | rofi -dmenu -i -p "$dev")
        [[ "$action" == Cancel* || -z "$action" ]] && return
        local name="$dev (DHCP)"
        if ! nmcli connection add type ethernet ifname "$dev" con-name "$name" \
            ipv4.method auto ipv4.dhcp-client-id ll ipv6.method auto >/dev/null 2>&1; then
            show_error "Could not create a profile for $dev" "Check that NetworkManager manages this device."
            return
        fi
        local out
        out=$(nmcli -w 40 connection up id "$name" 2>&1)
        if [[ $? -eq 0 ]]; then
            notify "Connected" "$name is up on $dev."
        else
            show_error "Could not activate $name" "$out"
        fi
        return
    fi

    local name="$key"
    local state
    state=$(nmcli -t -f NAME,TYPE,DEVICE,STATE connection show 2>/dev/null \
        | awk -F: -v n="$name" '$1 == n { print $4; exit }')

    if [[ "$state" == "activated" ]]; then
        local action
        action=$(printf '%s\n' "  Disconnect" "  Forget profile" "Cancel" \
            | rofi -dmenu -i -p "$name")
        case "$action" in
            *"Disconnect"*)
                nmcli connection down id "$name" >/dev/null 2>&1 \
                    && notify "Disconnected" "$name is down."
                ;;
            *"Forget profile"*)
                nmcli connection delete id "$name" >/dev/null 2>&1 \
                    && notify "Forgotten" "$name was removed."
                ;;
        esac
        return
    fi

    # Not connected: offer to connect, and to unpin the profile from an
    # interface name (USB tethering interfaces change name on every re-plug).
    local bound
    bound=$(nmcli -g connection.interface-name connection show "$name" 2>/dev/null)
    local action
    if [[ -n "$bound" && "$bound" != "--" ]]; then
        action=$(printf '%s\n' "󰓥  Connect" "󰔡  Unpin from interface $bound" "Cancel" \
            | rofi -dmenu -i -p "$name")
    else
        action=$(printf '%s\n' "󰓥  Connect" "Cancel" | rofi -dmenu -i -p "$name")
    fi

    case "$action" in
        *"Unpin from interface"*)
            if nmcli connection modify id "$name" connection.interface-name "" >/dev/null 2>&1; then
                notify "Unpinned" "$name will follow any ethernet device (USB tethering)."
            else
                show_error "Could not unpin $name" "NetworkManager refused the change."
            fi
            ;;
        *"Connect"*)
            local out
            out=$(nmcli -w 45 connection up id "$name" 2>&1)
            if [[ $? -eq 0 ]]; then
                notify "Connected" "$name is up."
            else
                show_error "Could not connect $name" "$out"
            fi
            ;;
    esac
}

# ------------------------------------------------------------------ main ---

main_menu() {
    local wifi_state="enabled" ssid="" signal=""
    if ! nmcli -t -f WIFI general 2>/dev/null | grep -q enabled; then
        wifi_state="disabled"
    else
        ssid=$(nmcli -t -f GENERAL.CONNECTION device show "$(wifi_device)" 2>/dev/null | cut -d: -f2-)
        signal=$(nmcli -t -f IN-USE,SIGNAL device wifi list 2>/dev/null | grep '^\*' | cut -d: -f2)
    fi

    local wifi_entry
    if [[ "$wifi_state" == "enabled" ]]; then
        wifi_entry="󰤨  Wi-Fi: ${ssid:-offline}${signal:+ ($signal%)}"
    else
        wifi_entry="󱚽  Wi-Fi: disabled"
    fi

    local eth_summary
    eth_summary=$(nmcli -t -f NAME,TYPE,DEVICE,STATE connection show 2>/dev/null \
        | awk -F: '$2 == "802-3-ethernet" && $4 == "activated" { printf "%s ", $1 }')

    local options
    options=$(printf '%s\n' \
        "$wifi_entry" \
        "󰤨  Choose a Wi-Fi network" \
        "󰈀  Wired / USB tethering${eth_summary:+: $eth_summary}" \
        "󱛅  Turn Wi-Fi off" \
        "󰔡  Advanced settings (nm-connection-editor)")

    local choice
    choice=$(printf '%s\n' "$options" | rofi -dmenu -i -p "Network" -selected-row 0)
    [[ -z "$choice" ]] && return

    case "$choice" in
        *"Turn Wi-Fi off"*)
            nmcli radio wifi off >/dev/null 2>&1 && notify "Wi-Fi" "Turned off."
            ;;
        *"Choose a Wi-Fi network"*)
            wifi_menu
            ;;
        *"Wired / USB tethering"*)
            wired_menu
            ;;
        *"Advanced settings"*)
            nm-connection-editor &
            ;;
        *)
            # First entry: current Wi-Fi status -> open the network list.
            wifi_menu
            ;;
    esac
}

main_menu "$@"
