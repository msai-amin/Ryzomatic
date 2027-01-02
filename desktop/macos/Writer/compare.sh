#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Writer/evaluation
binary="$PWD/Writer/evaluation/compare"
if [[ "$1" = verifier || "$1" = apple-strict || "$1" = papers ]]; then
    work=$(mktemp -d "$PWD/Writer/evaluation/verifier.XXXXXX")
    trap 'rm -rf "$work"' EXIT
    binary="$work/compare"
fi
swiftc -D WRITER_EVALUATION -j 6 -target arm64-apple-macosx14.0 \
    PageLayout.swift PaperLayout.swift BM25.swift Verification.swift StudyScope.swift Citations.swift Workspace.swift \
    Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift Maintenance.swift \
    GraphTools.swift Extraction.swift Discussion.swift Lab.swift Project.swift Intelligence.swift \
    Review.swift Local.swift Audiobook.swift Narration.swift Research.swift Visualization.swift \
    PaperTools.swift DesktopAI.swift WriterSupport.swift Writer/AIComparison.swift Writer/PaperComparison.swift -o "$binary"
case "$1" in
    apple) Writer/evaluation/compare ;;
    local) node Writer/test-image.mjs Research-Pro --compare ;;
    checks) sandbox-exec -p '(version 1)(allow default)(deny network*)' Writer/evaluation/compare --checks ;;
    verifier|apple-strict|papers)
        root="$PWD/.build/Apple-first/Ryzomatic Research Pro.app/Contents/Resources/Offline"
        test -s "$root/Verifier/verify.py"
        ln -s "$root" "$work/Offline"
        if [[ "$1" = papers ]]; then
            deny='(version 1)(allow default)(deny network*)'
            loopback='(allow network-bind network-inbound (local ip "localhost:*"))(allow network-inbound network-outbound (remote ip "localhost:*"))'
            for name in "${@:2}"; do
                flags=(--papers "$name" -strictAcademic YES -strictAcademic30 YES)
                case "$name" in
                    edits-apple) "$binary" --papers "$name" ;;
                    edits-llama|edits-qwen) sandbox-exec -p "$deny$loopback" "$binary" --papers "$name" ;;
                    apple) "$binary" "${flags[@]}" ;;
                    verifier) sandbox-exec -p "$deny" "$binary" "${flags[@]}" ;;
                    byo)
                        test "$(shasum -a 256 Writer/evaluation/byo.gguf | cut -d' ' -f1)" = 2e8040ceae7815abe0dcb3540b9995eaa1fa0d2ca9e797d0a635ae4433c68c2d
                        sandbox-exec -p "$deny$loopback" "$binary" --papers byo
                        ;;
                    llama|qwen) sandbox-exec -p "$deny$loopback" "$binary" "${flags[@]}" ;;
                    *) exit 2 ;;
                esac
            done
        elif [[ "$1" = verifier ]]; then
            sandbox-exec -p '(version 1)(allow default)(deny network*)' "$binary" \
                --verifier -strictAcademic YES -strictAcademic30 YES
        else
            "$binary" --verifier --apple -strictAcademic YES -strictAcademic30 YES
        fi
        ;;
    *) exit 2 ;;
esac
