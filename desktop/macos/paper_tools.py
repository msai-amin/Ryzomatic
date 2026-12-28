"""Offline PDF rewriting and text-only EPUB export. No shell commands or network."""
import html
import io
import json
import re
import sys
import uuid
import zipfile
from datetime import datetime, timezone
from pathlib import Path


def epub(folder, destination, title):
    pages = sorted((p for p in folder.glob("page-*.txt") if p.stem[5:].isdigit()),
                   key=lambda p: int(p.stem[5:]))
    if not pages:
        raise ValueError("No pages")
    title = html.escape(title)
    ident = uuid.uuid4()
    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    with zipfile.ZipFile(destination, "x", compression=zipfile.ZIP_DEFLATED) as z:
        z.writestr("mimetype", "application/epub+zip", compress_type=zipfile.ZIP_STORED)
        z.writestr("META-INF/container.xml", '<?xml version="1.0"?>'
                   '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
                   '<rootfiles><rootfile full-path="content.opf" media-type="application/oebps-package+xml"/>'
                   '</rootfiles></container>')
        manifest, spine, toc = [], [], []
        for i, path in enumerate(pages, 1):
            name = f"p{i}.xhtml"
            lines = path.read_text(encoding="utf-8").splitlines()
            body = "".join(f"<p>{html.escape(line)}</p>" for line in lines if line.strip() and
                           all(ord(char) >= 32 or char == "\t" for char in line))
            z.writestr(name, f'<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Page {i}</title>'
                       f'</head><body><h2>Page {i}</h2>{body}</body></html>')
            manifest.append(f'<item id="p{i}" href="{name}" media-type="application/xhtml+xml"/>')
            spine.append(f'<itemref idref="p{i}"/>')
            toc.append(f'<li><a href="{name}">Page {i}</a></li>')
        z.writestr("nav.xhtml", '<html xmlns="http://www.w3.org/1999/xhtml" '
                   'xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Contents</title></head>'
                   f'<body><nav epub:type="toc"><h1>{title}</h1><ol>{"".join(toc)}</ol></nav></body></html>')
        z.writestr("content.opf", '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">'
                   '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
                   f'<dc:identifier id="uid">urn:uuid:{ident}</dc:identifier><dc:title>{title}</dc:title>'
                   f'<dc:language>und</dc:language><meta property="dcterms:modified">{stamp}</meta></metadata>'
                   '<manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'
                   f'{"".join(manifest)}</manifest><spine>{"".join(spine)}</spine></package>')


def rewrite(request):
    sys.path.insert(0, str(Path(__file__).resolve().parent / "Paper"))
    from pypdf import PdfReader, PdfWriter

    output = Path(request["output"])
    writer = PdfWriter()
    for item in request["sources"]:
        path = Path(item["file"])
        size = path.stat().st_size
        with path.open("rb") as stream:
            stream.seek(max(0, size - 1024))
            trailer = re.search(rb"startxref\s+(\d{1,18})\s*$", stream.read())
        # Only supply a missing final marker when the trailer still points into the file.
        if trailer and 0 < int(trailer[1]) < size:
            reader = PdfReader(io.BytesIO(path.read_bytes() + b"\n%%EOF\n"), strict=False)
        else:
            reader = PdfReader(path, strict=False)
        if reader.is_encrypted:
            raise ValueError("Encrypted PDFs cannot be rewritten.")
        if not request["strip"] and not writer.pages and reader.metadata:
            writer.add_metadata({k: str(v) for k, v in reader.metadata.items() if isinstance(v, str)})
        pages = item.get("pages") or list(range(len(reader.pages)))
        for index in pages:
            if not 0 <= index < len(reader.pages):
                raise ValueError("Page outside document")
            page = writer.add_page(reader.pages[index])
            if item["rotation"]:
                page.rotate(item["rotation"])
            if request["strip"]:
                page.pop("/Metadata", None)
    if not writer.pages:
        raise ValueError("Empty output")
    if request["strip"]:
        writer.metadata = None
    with output.open("xb") as stream:
        writer.write(stream)
    if len(PdfReader(output, strict=True).pages) != len(writer.pages):
        raise ValueError("Page count changed during rewrite")


if __name__ == "__main__":
    job = json.load(sys.stdin)
    if job["kind"] == "epub":
        epub(Path(job["folder"]), job["output"], job["title"])
    else:
        rewrite(job)
