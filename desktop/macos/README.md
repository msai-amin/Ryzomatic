# Ryzomatic for macOS 0.2.0

Local-first companion to the web reader, built with SwiftUI, PDFKit and
AVSpeechSynthesizer. Requires macOS 14+ and Apple Command Line Tools to build.
No web server, Supabase account, cloud API key or npm install is needed.

From the repository root:

    bash desktop/macos/build.sh
    open desktop/macos/.build/Ryzomatic.app

The app is ad-hoc signed for the build machine, not notarized for distribution.
Quit the app before replacing an installed copy.

## Reading and speech

Use Command-O for unlocked PDFs, UTF-8 text or Markdown (displayed as text).
Select text or use the current page. The playback bar reads that passage using
a macOS voice. Set the voice and rate before starting. The speaker beside an
answer reads the answer.

For local neural speech, install uv and run `bash desktop/macos/setup-piper.sh`
from the repository root. This downloads Python, Piper and the US English
Lessac medium voice once. Restart the app and select Piper in the voice menu.
The runtime and weights live under ~/Library/Application Support/Ryzomatic/Piper,
outside the app bundle. Speech is rendered locally before playback; longer
passages take longer to start. The temporary WAV is removed after rendering.

## Library research

Search (Command-Shift-F) ranks passages across imported documents using
Apple's local English sentence embeddings and keywords. If the English model
is unavailable, only keyword matching is used. Select a result to open its
page. Results show the best passage per page, up to 100 pages. Notes and
chat are not indexed.

Graph connects documents by shared terms and embedding similarity. Select
a neighbor to recenter the graph. These links suggest related reading, not
verified citations or factual relationships.

On import or first launch, Vision recognizes pages without selectable text
offline. The viewfinder button runs OCR on a page with incomplete text or
displays a cached scan. Recognized text feeds search, page chat and speech,
without modifying the PDF. Check scans against the original for OCR errors.
Wait for indexing to finish for complete results. Unencrypted text and
vectors are cached in per-document .research.plist files beside the library.

## Local chat

Install Ollama and a local text model, e.g. run ollama pull llama3.2:1b (one-time
download). Start Ollama inside the app, or run ollama serve and refresh the
model list. An app-started server runs with cloud features disabled and is
stopped on quit. An existing server stays running; only use a trusted local
server. The app connects to 127.0.0.1:11434, rejects redirects and filters out
cloud and remote entries. It does not download models automatically.

Each question uses the first 6,000 characters of the page or selection including
its label, plus up to four recent messages for that document. It is not a
whole-book search. Responses appear when generation completes.

The app stores document copies and unencrypted notes, position and chat history
in ~/Library/Application Support/Ryzomatic. Removing a book removes the local
copy and associated records, not the original. No sync with the web app.

## Smoke test

After building, from this directory:

    swiftc Local.swift Research.swift Smoke.swift -o .build/smoke
    .build/smoke
    .build/smoke llama3.2:1b

Only the last command requires a running model server. Tests use temporary
synthetic content and check installed voices without playing sound.
