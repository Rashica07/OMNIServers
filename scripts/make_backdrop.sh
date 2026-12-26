#!/bin/bash
# Draws the picture behind the glass panes, once, for both apps: our own cube, blurred and darkened (light: blurred and faded).
# It is made in advance because live blur would cost graphics power while a game server is running.
# Needs ImageMagick (`magick`). Usage: scripts/make_backdrop.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cube="$root/site/assets/icons/icon-512.png"
mac="$root/apps/mac/craftpanel-Swift/craftpanel-Swift/Resources"
desktop="$root/apps/desktop/src/CraftPanel.App/Assets"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# Two cubes, one on the left edge and one top right, on a canvas with a margin so the blur has no hard border.
magick -size 1600x1120 xc:none \
  \( "$cube" -resize 900x900 -background none -rotate -14 \) -gravity NorthWest -geometry -190+60 -composite \
  \( "$cube" -resize 760x760 -background none -rotate 22 -channel A -evaluate multiply .75 +channel \) -gravity NorthWest -geometry +880-90 -composite \
  "$tmp/cubes.png"

finish() { # base colour, blurred layer, output name. A little noise hides the steps a dark gradient shows on 8-bit screens.
  magick -size 1600x1120 "xc:$1" "$2" -composite -gravity center -crop 1280x800+0+0 +repage -resize 1600x1000 \
    -seed 7 -attenuate .12 +noise Gaussian -strip -sampling-factor 4:4:4 -quality 90 "$tmp/$3.jpg"
  cp "$tmp/$3.jpg" "$mac/$3.jpg"; cp "$tmp/$3.jpg" "$desktop/$3.jpg"
}
magick "$tmp/cubes.png" -channel RGBA -blur 0x70 +channel -modulate 62,135 "$tmp/dark.png"
magick "$tmp/cubes.png" -channel RGBA -blur 0x70 +channel -modulate 135,120 -channel A -evaluate multiply .30 +channel "$tmp/light.png"
finish '#07090E' "$tmp/dark.png" backdrop-dark
finish '#EAEAEE' "$tmp/light.png" backdrop-light
