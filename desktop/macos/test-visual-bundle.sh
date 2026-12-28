#!/bin/bash
# Run from desktop/macos with a mounted app and the VisualizationCheck binary.
set -euo pipefail
app=$(cd "$1" && pwd -P)
root="$app/Contents/Resources/Offline"
test -x "$root/Manim/bin/python"
codesign --verify --strict "$app"
lipo "$app/Contents/MacOS/Ryzomatic" -verify_arch arm64
"$root/Manim/bin/python" -IB check_manim_links.py "$root/Manim"
for script in visualize.py manim_scene.py; do cmp "$script" "$root/$script"; done
work=$(mktemp -d "$PWD/.build/verify-visual.XXXXXX")
echo "Offline test artifacts: $work"
mkdir "$work/home" "$work/.build"
cp "$2" "$work/check"
if [[ -n "${3:-}" ]]; then
    cmp paper_tools.py "$root/paper_tools.py"
    cp "$3" "$work/paper"
    cp test_paper_tools.py "$work/"
fi
ln -s "$root" "$work/Offline"
cp test_visualize.py "$work/"
ln -s "$root/visualize.py" "$work/visualize.py"
# Inherit denial into the native worker and all subprocesses. Nothing outside
# the mounted .app can supply the runtime via the development search paths.
profile='(version 1)
(allow default)
(deny network*)
(deny file-read*
  (subpath "/opt/homebrew")
  (subpath "/usr/local")
  (subpath "/Library/Frameworks/Python.framework")
  (subpath (param "DEV"))
  (subpath (param "UV"))
  (subpath (param "LIBRARY")))'
isolated() {
    /usr/bin/sandbox-exec -D "DEV=$HOME/Library/Application Support/Ryzomatic Tools" \
        -D "UV=$HOME/.local/share/uv" -D "LIBRARY=$HOME/Library/Application Support/Ryzomatic" \
        -p "$profile" /usr/bin/env -i PATH=/usr/bin:/bin HOME="$work/home" \
        CFFIXED_USER_HOME="$work/home" TMPDIR="$work/home" LANG=en_US.UTF-8 "$@"
}
# Assert that the profile denies socket creation before invoking the tests.
isolated "$root/Manim/bin/python" -IB -c '
import socket
try:
    sock = socket.socket()
    sock.bind(("127.0.0.1", 0))
except PermissionError:
    print("PASS network unavailable")
else:
    raise RuntimeError("Network sandbox not enforced")
'
cd "$work"
isolated "$root/Manim/bin/python" -IB test_visualize.py
isolated ./check --offline --ui --movie
if [[ -x ./paper ]]; then
    isolated "$root/Manim/bin/python" -IB test_paper_tools.py "$root"
    isolated ./paper --ui
fi
