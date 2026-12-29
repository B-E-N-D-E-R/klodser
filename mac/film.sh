#!/bin/sh
# Renders docs/klodser.mp4 and docs/klodser-film.webp with the screensaver's own renderer. Takes about two minutes.
# Run build.sh first. Needs ffmpeg, and Python with Pillow.
set -e
cd "$(dirname "$0")"
F="-fobjc-arc -O2 -Wall -mmacosx-version-min=14.0 -framework Foundation -framework AppKit -framework Metal -framework QuartzCore -framework JavaScriptCore -framework CoreText -framework CoreGraphics"
xcrun --sdk macosx clang $F film.m KlodserRenderer.m -o build/film
film() { build/film build/Klodser.saver/Contents/Resources "$@"; }
# the fourteenth build; its first brick lands after 2.86 s, and then one every 2.21 s
at() { awk -v t="$1" 'BEGIN { printf "%.6f", 13 * 35.6 / 0.7 + t }'; }
# the whole build, 37 s: a new colour with every second brick
film 1920 1080 60 $(at 0) black $(at 7.4) red $(at 11.82) yellow $(at 16.25) blue $(at 20.68) green $(at 25.1) white $(at 29.54) multicolour $(at 37) |
	ffmpeg -v error -y -f rawvideo -pix_fmt rgba64le -s 1920x1080 -r 60 -i - \
	-vf "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p,setparams=range=tv:color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709" \
	-c:v libx264 -preset slow -profile:v high -level 4.2 -refs 4 -crf 17 -aq-mode 3 -g 240 -movflags +faststart -map_metadata -1 -fflags +bitexact -flags:v +bitexact ../docs/klodser.mp4
# the last seven bricks, 17.5 s, for the README: a new colour with every brick, and the end blends into the beginning
film 1200 675 25 $(at 18.9) black $(at 20.68) red $(at 22.89) yellow $(at 25.1) blue $(at 27.32) green $(at 29.54) white $(at 31.75) multicolour $(at 36.4) loop |
	ffmpeg -v error -f rawvideo -pix_fmt rgba64le -s 1200x675 -r 25 -i - -sws_dither ed -f rawvideo -pix_fmt rgb24 - |
	python3 -c '
import sys
from PIL import Image
W, H, frames = 1200, 675, []
while len(raw := sys.stdin.buffer.read(W * H * 3)) == W * H * 3: frames.append(Image.frombytes("RGB", (W, H), raw))
# kmax=1 stores every frame whole, or the blends leave smears
frames[0].save("../docs/klodser-film.webp", save_all=True, append_images=frames[1:], duration=40, loop=0, quality=85, method=4, kmin=0, kmax=1)'
ls -l ../docs/klodser.mp4 ../docs/klodser-film.webp
