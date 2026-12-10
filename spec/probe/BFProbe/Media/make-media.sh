#!/bin/sh
# How the files in this folder were made (BF Probe v7, look test). Not needed to run the probe.
# Needs fontTools and brotli (the site's fonts are woff2) and ImageMagick. Run from anywhere:
#   python3 -m venv /tmp/bf-fonts && /tmp/bf-fonts/bin/pip install fonttools brotli
#   sh make-media.sh /path/to/bureaucracy-forever
set -eu
site=${1:?path to the guild site repo}
out=$(cd "$(dirname "$0")" && pwd)
py=${PYTHON:-/tmp/bf-fonts/bin/python}
"$py" - "$site/app/fonts" "$out" <<'PY'
import sys
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
src, out = sys.argv[1:3]
def load(name):
    f = TTFont(f"{src}/{name}.woff2"); f.flavor = None; return f
def save(f, name):
    f.flavor = None; f.save(f"{out}/{name}.ttf")
arch = lambda: load("archivo-latin")
for w, n in ((400, "Regular"), (500, "Medium"), (600, "SemiBold")):
    save(instantiateVariableFont(arch(), {"wght": w}), f"Archivo-{n}")
news = lambda: load("newsreader-latin")
for w, n in ((400, "Regular"), (600, "SemiBold")):
    save(instantiateVariableFont(news(), {"wght": w, "opsz": 16}), f"Newsreader-{n}")
save(load("cinzel-600-latin"), "Cinzel-SemiBold")
save(arch(), "Archivo-Variable")  # as it is, to see which weight the game picks
PY
for f in archivo cinzel newsreader; do cp "$site/app/fonts/$f-OFL.txt" "$out/$f-OFL.txt"; done
# The game wants power-of-two sizes, 32-bit uncompressed TGA with alpha.
magick "$site/public/brand/wordmark.png" -resize 256x64 -background none -gravity center -extent 256x64 \
  -alpha on -compress none "TGA:$out/Wordmark.tga"
magick "$site/public/brand/mark.png" -resize 128x128 -background none -gravity center -extent 128x128 \
  -alpha on -compress none "TGA:$out/Mark.tga"
# A white rounded square (radius 12 of 64) for the nine-piece test.
magick -size 64x64 xc:none -fill white -draw "roundrectangle 0,0 63,63 12,12" \
  -alpha on -compress none "TGA:$out/RoundedSquare.tga"
# A white circle (the mask for the round item icon, panel 3).
magick -size 64x64 xc:none -fill white -draw "circle 31.5,31.5 31.5,0" \
  -alpha on -compress none "TGA:$out/Circle.tga"
