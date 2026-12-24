#!/bin/bash
# Build a relocatable arm64 runtime, independent of the speech/QA packages.
set -euo pipefail
cd "$(dirname "$0")"
test "$(uname -m)" = arm64
dest="$1/Manim"
test ! -e "$dest"
cache="$PWD/.build/manim-native"
mkdir -p "$cache"
tools="$cache/tools"
if [[ ! -x "$tools/bin/python" ]]; then uv venv --python 3.12 "$tools"; fi
uv pip install --python "$tools/bin/python" meson==1.9.2 ninja==1.13.0 meson-python==0.18.0
work=$(mktemp -d "$cache/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
src() {
    local file="$cache/$1"
    if [[ ! -s "$file" ]]; then
        curl --retry 3 -fsSL "$3/$1" -o "$work/$1"
        mv "$work/$1" "$file"
    fi
    echo "$2  $file" | shasum -a 256 -c -
}
src pixman-0.46.4.tar.gz d09c44ebc3bd5bee7021c79f922fe8fb2fb57f7320f55e97ff9914d2346a591c https://cairographics.org/releases
src cairo-1.18.4.tar.xz 445ed8208a6e4823de1226a74ca319d3600e83f6369f99b14265006599c32ccb https://cairographics.org/releases
src pycairo-1.29.2.tar.gz 3e69fff74fe64f5ba2dfa31f67c6bdf26413342574047437d2ac520d35e9a489 https://files.pythonhosted.org/packages/source/p/pycairo
export PATH="$tools/bin:$PATH" MACOSX_DEPLOYMENT_TARGET=14.0
export PKG_CONFIG_LIBDIR="$work/prefix/lib/pkgconfig"
unset PKG_CONFIG_PATH
# Cairo's image backend is sufficient for the fixed scenes. In particular,
# don't let Meson auto-detect Homebrew X11, fontconfig or freetype libraries.
native() {
    local name="$1" archive="$2"
    shift 2
    tar -xf "$cache/$archive" -C "$work"
    meson setup "$work/$name-build" "$work/$name" --prefix="$work/prefix" \
        --libdir=lib --buildtype=release --wrap-mode=nodownload "$@"
    meson compile -C "$work/$name-build" -j 6
    meson install -C "$work/$name-build"
}
native pixman-0.46.4 pixman-0.46.4.tar.gz -Dtests=disabled -Ddemos=disabled -Dlibpng=disabled -Dgtk=disabled
native cairo-1.18.4 cairo-1.18.4.tar.xz -Dauto_features=disabled -Dquartz=enabled
base=$(dirname "$(dirname "$(realpath "$tools/bin/python")")")
rt="$work/Manim"
lib="$rt/lib/python3.12"
site="$lib/site-packages"
mkdir -p "$rt/bin" "$site" "$rt/Licenses"
cp "$base/bin/python3.12" "$rt/bin/python"
cp "$base/lib/libpython3.12.dylib" "$rt/lib/"
install_name_tool -id @rpath/libpython3.12.dylib "$rt/lib/libpython3.12.dylib"
codesign -fs - "$rt/lib/libpython3.12.dylib"
rsync -a --exclude=__pycache__ --exclude=site-packages "$base/lib/python3.12/" "$lib/"
uv pip install --python "$tools/bin/python" --target "$work/packages" --no-deps \
    --link-mode=copy -r manim-requirements.txt
uv pip install --python "$tools/bin/python" --target "$work/bindings" --no-build-isolation \
    --no-cache --no-deps "$cache/pycairo-1.29.2.tar.gz"
rsync -a --exclude=__pycache__ --exclude=/bin --exclude=direct_url.json "$work/packages/" "$work/bindings/" "$site/"
cp "$work"/cairo-1.18.4/COPYING* "$rt/Licenses/"
cp "$work/pixman-0.46.4/COPYING" "$rt/Licenses/Pixman.txt"
cp manim-requirements.txt "$rt/"
# Ship the native libraries beside the binding and use only loader-relative links.
cairo="$site/cairo/libcairo.2.dylib"
pixman="$site/cairo/libpixman-1.0.dylib"
binding=$(echo "$site"/cairo/_cairo.*.so)
cp -L "$work/prefix/lib/libcairo.2.dylib" "$cairo"
cp -L "$work/prefix/lib/libpixman-1.0.dylib" "$pixman"
install_name_tool -id @loader_path/libpixman-1.0.dylib "$pixman"
install_name_tool -id @loader_path/libcairo.2.dylib -change "$work/prefix/lib/libpixman-1.0.dylib" \
    @loader_path/libpixman-1.0.dylib "$cairo"
install_name_tool -change "$work/prefix/lib/libcairo.2.dylib" @loader_path/libcairo.2.dylib "$binding"
for bin in "$binding" "$cairo" "$pixman"; do codesign -fs - "$bin"; done
"$tools/bin/python" -IB check_manim_links.py "$rt" --relocate
mkdir -p "$1"
mv "$rt" "$dest"
