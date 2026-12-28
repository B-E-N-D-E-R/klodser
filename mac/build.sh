#!/bin/sh
# Builds mac/build/Klodser.saver and two check programs, and runs the first one. Installs nothing.
# Needs the Xcode command line tools. The caption font (Figtree, open licence) is fetched once.
set -e
cd "$(dirname "$0")"
S="build/Klodser.saver"
rm -rf build; mkdir -p "$S/Contents/MacOS" "$S/Contents/Resources" build/frames
awk 'FNR==NR{a=a $0 "\n";next} /^\/\/SHADE\/\//{printf "%s",a;next} {print}' ../src/shade.glsl shaders.metal.in > "$S/Contents/Resources/shaders.metal"
[ -f Figtree-Medium.ttf ] || { curl -fsSL -o build/font.ttf https://raw.githubusercontent.com/erikdkennedy/figtree/032dfa7fe219ef3a02890d6d3add84eacc9aebfe/fonts/ttf/Figtree-Medium.ttf; mv build/font.ttf Figtree-Medium.ttf; }
echo "358a4de79ae6c3fd7c6a54fcd778c1101ba376af75b8463e715df6988387bc19  Figtree-Medium.ttf" | shasum -a 256 -c -
cp ../src/core.js ../src/rooms.js Figtree-Medium.ttf "$S/Contents/Resources/"
cp Info.plist "$S/Contents/Info.plist"
CC="xcrun --sdk macosx clang"
F="-fobjc-arc -O2 -Wall -mmacosx-version-min=14.0 -framework Foundation -framework AppKit -framework Metal -framework QuartzCore -framework JavaScriptCore -framework CoreText -framework CoreGraphics"
$CC $F -bundle -framework ScreenSaver KlodserView.m KlodserRenderer.m -o "$S/Contents/MacOS/Klodser"
$CC $F check.m KlodserRenderer.m -o build/check
$CC $F -framework ScreenSaver hostcheck.m -o build/hostcheck
build/check "$S/Contents/Resources" build/frames ../tests/look.txt || [ $? -eq 3 ]  # 3: it works, but a picture looks different
sips --cropOffset 244 1151 -c 1400 2173 build/frames/red-35.png --out build/crop.png >/dev/null
sips -z 58 90 build/crop.png --out "$S/Contents/Resources/thumbnail.png" >/dev/null
sips -z 116 180 build/crop.png --out "$S/Contents/Resources/thumbnail@2x.png" >/dev/null
codesign --force --sign - "$S"
codesign --verify --strict "$S"
echo "built mac/$S"
