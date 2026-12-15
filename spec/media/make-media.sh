#!/bin/sh
# How the add-on's fonts and images in Media/ were made (#226; design/212-addon-look/DESIGN.md,
# Type and Shapes, lines and images). Not part of the add-on: it isn't in the zip.
# The fonts and their OFL texts are BF Probe v7's, which BF Probe v7 part one showed drawing in
# WoW Forever (spec/probe/BFProbe/Media/make-media.sh made them from the site's fonts); the
# variable Archivo isn't shipped, since it draws as semibold. The images are 32-bit uncompressed
# TGA with alpha at power-of-two sizes, as the game wants. Needs ImageMagick 7 (magick).
# Run from the repo root: sh spec/media/make-media.sh /path/to/bureaucracy-forever
set -eu
site=${1:?path to the guild site repo}
probe=spec/probe/BFProbe/Media
out=Media
mkdir -p "$out/Fonts" "$out/Icons"

for f in Archivo-Regular Archivo-Medium Archivo-SemiBold Newsreader-Regular Newsreader-SemiBold Cinzel-SemiBold; do
  cp "$probe/$f.ttf" "$out/Fonts/$f.ttf"
done
# Each file gets its own family and PostScript name: the game loads only one font per name (#375).
python3 -I spec/media/name-fonts.py
for f in archivo cinzel newsreader; do cp "$probe/$f-OFL.txt" "$out/Fonts/$f-OFL.txt"; done

tga() { magick "$@" -alpha on -compress none "TGA:$last"; }
# The wordmark at 512 x 128, sharp at window size 140%; the mark at 128 x 128 (as the probe's).
last="$out/Wordmark.tga"
tga "$site/public/brand/wordmark.png" -resize 512x128 -background none -gravity center -extent 512x128
last="$out/Mark.tga"
tga "$site/public/brand/mark.png" -resize 128x128 -background none -gravity center -extent 128x128
# A white rounded square, radius 12 of 64, cut in 9 pieces for every rounded box (as the probe's).
last="$out/RoundedSquare.tga"
tga -size 64x64 xc:none -fill white -draw "roundrectangle 0,0 63,63 12,12"
# A white circle: dots, toggle knobs and the round icon mask (as the probe's).
last="$out/Circle.tga"
tga -size 64x64 xc:none -fill white -draw "circle 31.5,31.5 31.5,0"
# The tick and the down caret, white strokes from the design's drawings (design/212-addon-look,
# app.js TICK and CARET) at 32 x 32, tinted in the game to their text's colour.
last="$out/Icons/Tick.tga"
tga -size 32x32 xc:none -fill none -stroke white -strokewidth 5 -draw "polyline 4.8,16.6 12.8,24 27.2,8"
last="$out/Icons/Caret.tga"
tga -size 32x32 xc:none -fill none -stroke white -strokewidth 5 -draw "polyline 4,10 16,22 28,10"
