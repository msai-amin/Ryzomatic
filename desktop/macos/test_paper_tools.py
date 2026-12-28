"""Use only the mounted Python runtime and packaged PDF worker."""
import runpy
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path


root = Path(sys.argv.pop(1)).resolve()
worker = runpy.run_path(str(root / "paper_tools.py"))
sys.path.insert(0, str(root / "Paper"))
from pypdf import PdfWriter


class ExportTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = Path(directory.name)

    def test_epub_reading_order_and_xml(self):
        title = "Survey <A> & B"
        for name, body in [("10", "Last page"), ("2", "Methods < 10 & > 0"),
                           ("1", "First page"), ("2.original", "Duplicate")]:
            (self.folder / f"page-{name}.txt").write_text(body, encoding="utf-8")
        path = self.folder / "reading.epub"
        worker["epub"](self.folder, path, title)
        with zipfile.ZipFile(path) as book:
            self.assertEqual(book.infolist()[0].filename, "mimetype")
            self.assertEqual(book.infolist()[0].compress_type, zipfile.ZIP_STORED)
            self.assertEqual(book.read("mimetype"), b"application/epub+zip")
            container = ET.fromstring(book.read("META-INF/container.xml"))
            package = ET.fromstring(book.read(container.find(".//{*}rootfile").get("full-path")))
            self.assertEqual(package.findtext(".//{*}title"), title)
            items = {e.get("id"): e.get("href") for e in package.findall(".//{*}item")}
            order = [items[e.get("idref")] for e in package.findall(".//{*}itemref")]
            nav = ET.fromstring(book.read(items["nav"]))
            self.assertEqual([a.get("href") for a in nav.findall(".//{*}a")], order)
            text = [ET.fromstring(book.read(p)).findtext(".//{*}p") for p in order]
            self.assertEqual(text, ["First page", "Methods < 10 & > 0", "Last page"])

    def test_pdf_rejects_invalid_page_and_existing_target(self):
        source = self.folder / "source.pdf"
        writer = PdfWriter()
        writer.add_blank_page(width=100, height=200)
        writer.write(source)
        before = source.read_bytes()
        dest = self.folder / "result.pdf"
        item = dict(file=source, rotation=0, pages=[1])
        request = dict(output=dest, sources=[item], strip=False)
        with self.assertRaisesRegex(ValueError, "outside document"):
            worker["rewrite"](request)
        self.assertFalse(dest.exists())
        item["pages"] = [0]
        dest.write_bytes(b"keep this file")
        with self.assertRaises(FileExistsError):
            worker["rewrite"](request)
        self.assertEqual(dest.read_bytes(), b"keep this file")
        self.assertEqual(source.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
