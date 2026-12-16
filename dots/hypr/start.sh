#!/usr/bin/env bash

waybar &
dunst &
hypridle &
awww-daemon &
~/.dotfiles/dots/hypr/scripts/battery-alert.sh &

# Start wallpaper cycling based on Last.fm scrobbles
(
  sleep 2
  python3 ~/.dotfiles/dots/hypr/background-cycle.py &
) &
