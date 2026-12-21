#!/usr/bin/env bash
# Makes Battle Team's app icons on every platform from its logo,
# assets_src/images/logo.png: a square picture that fills its edges, given by
# the designer of Battle Team on 2026-12-21. A new logo: put it there and run
#
#   tool/icons/generate_icons.sh
#
# from apps/battle_team. Needs ImageMagick 6 (convert, identify).
#
# The development and staging builds carry a DEV or STG band at the bottom
# (Android, the template's) or a flag in a corner (iOS and macOS: the Flag
# and Environment layers of their .icon, kept as they are).
set -euo pipefail

cd "$(dirname "$0")/../.."

logo=assets_src/images/logo.png
font=assets/fonts/Poppins-Black.ttf
band_colour='#13B9FD'
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT

# Every icon is cut from a 1024 px copy.
convert "$logo" -resize 1024x1024 "$tmp/logo.png"

# banded IN OUT LABEL TOP BOTTOM: IN with the band from TOP to its bottom
# edge, LABEL written in the middle of TOP to BOTTOM.
banded() {
  local in=$1 out=$2 label=$3 top=$4 bottom=$5
  local width height text_height y
  width=$(identify -format %w "$in")
  height=$(identify -format %h "$in")
  convert -background none -fill black -font "$font" \
    -pointsize $(((bottom - top) * 80 / 100)) label:"$label" \
    -trim +repage "$tmp/label.png"
  text_height=$(identify -format %h "$tmp/label.png")
  y=$(((top + bottom - text_height) / 2))
  convert "$in" -fill "$band_colour" \
    -draw "rectangle 0,$top $((width - 1)),$((height - 1))" \
    "$tmp/label.png" -gravity north -geometry +0+"$y" -composite "$out"
}

# padded OUT CANVAS: the logo 1024 px a side in the middle of a CANVAS px
# square, the rest its own edges drawn outward and blurred, for the
# icons a launcher cuts into a shape of its own.
padded() {
  local out=$1 canvas=$2
  local offset=$(((canvas - 1024) / 2))
  convert "$tmp/logo.png" -virtual-pixel edge \
    -set option:distort:viewport "${canvas}x${canvas}-${offset}-${offset}" \
    -distort SRT 0 +repage -blur 0x60 \
    "$tmp/logo.png" -gravity center -composite "$out"
}

# rounded IN OUT: IN with its corners rounded, the rest see-through.
rounded() {
  convert "$1" \
    \( +clone -alpha off -fill black -colorize 100 -fill white \
       -draw "roundrectangle 0,0 1023,1023 184,184" \) \
    -alpha off -compose CopyOpacity -composite "$2"
}

# circle IN OUT: the round cut of IN, the rest see-through.
circle() {
  convert "$1" \
    \( +clone -alpha off -fill black -colorize 100 -fill white \
       -draw "circle 511.5,511.5 511.5,0" \) \
    -alpha off -compose CopyOpacity -composite "$2"
}

# sized IN OUT SIZE [MARGIN]: IN SIZE px a side, MARGIN px see-through
# around it.
sized() {
  local inner=$(($3 - 2 * ${4:-0}))
  convert "$1" -resize "${inner}x${inner}" -background none -gravity center \
    -extent "$3x$3" -strip "$2"
}

densities=(mdpi hdpi xhdpi xxhdpi xxxhdpi)
scales=(2 3 4 6 8) # Halves: mdpi is 1, hdpi 1.5.

# Android, one set per flavour. The adaptive icon's layers are 108 dp, of
# which a launcher shows the middle 72: the logo fills those. The band is the
# template's: the bottom 149 px of 1024.
band_top=875
for flavour in main: development:DEV staging:STG; do
  name=${flavour%%:*}
  label=${flavour#*:}
  res=android/app/src/$name/res
  square=$tmp/logo.png
  padded "$tmp/adaptive.png" 1536
  if [[ -n $label ]]; then
    banded "$tmp/logo.png" "$tmp/$name.png" "$label" "$band_top" 1024
    square=$tmp/$name.png
    banded "$tmp/adaptive.png" "$tmp/adaptive.png" "$label" \
      $((256 + band_top)) 1280
  fi
  rounded "$square" "$tmp/rounded.png"
  circle "$square" "$tmp/circle.png"
  sized "$square" "android/app/src/$name/ic_launcher-playstore.png" 512
  for i in "${!densities[@]}"; do
    dir=$res/mipmap-${densities[$i]}
    scale=${scales[$i]}
    sized "$tmp/rounded.png" "$dir/ic_launcher.png" $((24 * scale)) "$scale"
    sized "$tmp/circle.png" "$dir/ic_launcher_round.png" $((24 * scale)) "$scale"
    mkdir -p "$res/drawable-${densities[$i]}"
    sized "$tmp/adaptive.png" \
      "$res/drawable-${densities[$i]}/ic_launcher_foreground.png" $((54 * scale))
  done
done

# Android's splash before Flutter draws, on Android 11 and older: 192 dp.
rounded "$tmp/logo.png" "$tmp/rounded.png"
for i in "${!densities[@]}"; do
  dir=android/app/src/main/res/drawable-${densities[$i]}
  mkdir -p "$dir"
  sized "$tmp/rounded.png" "$dir/ic_launch_image.png" $((96 * ${scales[$i]}))
done

# iOS and macOS: the logo layer of each .icon, and the launch image.
for platform_icons in ios/Runner/AppIcons macos/AppIcons; do
  for icon in AppIcon AppIcon-dev AppIcon-stg; do
    sized "$tmp/logo.png" "$platform_icons/$icon.icon/Assets/Logo.png" 1024
  done
done
for launch in ios/Runner macos/Runner; do
  for x in 1 2 3; do
    sized "$tmp/rounded.png" \
      "$launch/Assets.xcassets/LaunchImage.imageset/LaunchImage@${x}x.png" \
      $((150 * x))
  done
done

# Web. A maskable icon keeps what matters in its middle 80 %.
sized "$tmp/logo.png" web/icons/Icon-192.png 192
sized "$tmp/logo.png" web/icons/Icon-512.png 512
padded "$tmp/maskable.png" 1280
sized "$tmp/maskable.png" web/icons/Icon-maskable-192.png 192
sized "$tmp/maskable.png" web/icons/Icon-maskable-512.png 512
sized "$tmp/rounded.png" web/favicon.png 32
sized "$tmp/rounded.png" web/icons/favicon.png 32

# Windows.
convert "$tmp/rounded.png" -define icon:auto-resize=256,128,64,48,32,24,16 \
  windows/runner/resources/app_icon.ico
