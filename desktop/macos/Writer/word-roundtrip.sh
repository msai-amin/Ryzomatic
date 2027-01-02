#!/bin/bash
# Only the synthetic fixture created in this invocation is opened in Word.
set -euo pipefail
cd "$(dirname "$0")"
test -d '/Applications/Microsoft Word.app' || { echo 'SKIP: Microsoft Word is not installed.'; exit 77; }
mkdir -p evaluation
work=$(mktemp -d "$PWD/evaluation/word.XXXXXX")
input="$work/Writer-$(basename "$work").docx"
output="$work/Word-resaved.docx"
WRITER_WORD_FIXTURE="$input" node acceptance.mjs
osascript - "$input" "$output" <<'APPLESCRIPT'
on run paths
    set sourcePath to item 1 of paths
    set destinationPath to item 2 of paths
    set sourceFile to POSIX file sourcePath as alias
    set sourceName to name of (info for sourceFile)
    tell application "Microsoft Word"
        open sourceFile
        set testDoc to document sourceName
        save as testDoc file name destinationPath file format format document default
        close testDoc saving no
    end tell
end run
APPLESCRIPT
test -s "$output"
WRITER_WORD_SAVED="$output" node acceptance.mjs
printf 'Word round trip passed. Artifacts: %s\n' "$work"
