"""Local bibliography adapter. Data goes over stdin/stdout, never a network service."""
import json
from pathlib import Path
import re
import sys
import warnings
import uuid

import bibtexparser
import rispy
from citeproc import Citation, CitationItem, CitationStylesBibliography, CitationStylesStyle, formatter
from citeproc.source.json import CiteProcJSON

KINDS = {
    "article-journal": ("article", "JOUR", "journalArticle"),
    "book": ("book", "BOOK", "book"),
    "chapter": ("incollection", "CHAP", "bookSection"),
    "paper-conference": ("inproceedings", "CONF", "conferencePaper"),
    "thesis": ("phdthesis", "THES", "thesis"),
    "report": ("techreport", "RPRT", "report"),
    "webpage": ("misc", "ELEC", "webpage"),
}
STYLES = {"apa", "modern-language-association", "chicago-author-date", "ieee"}


def clean(value):
    return " ".join(str(value or "").split())


def kind(value):
    for name, aliases in KINDS.items():
        if value == name or value in aliases:
            return name
    return "article-journal"


def record(title, authors, date, category, **fields):
    year = re.search(r"\b\d{4}\b", str(date))
    return dict(id=str(uuid.uuid4()), title=clean(title), authors="; ".join(clean(a) for a in authors if a),
                year=year[0] if year else "", kind=kind(category),
                **{k: clean(v) for k, v in fields.items()})


def names(creators):
    return [a.get("literal") or a.get("name") or ", ".join(filter(None, [
        a.get("family") or a.get("lastName"), a.get("given") or a.get("firstName")]))
        for a in creators if a.get("creatorType", "author") == "author"]


def parse(fmt, text):
    if fmt == "bib":
        from bibtexparser.customization import convert_to_unicode
        parser = bibtexparser.bparser.BibTexParser(common_strings=True)
        parser.customization = convert_to_unicode
        for r in bibtexparser.loads(text, parser=parser).entries:
            yield record(r.get("title"), re.split(r"\s+and\s+", r.get("author", "")), r.get("year"),
                         r.get("ENTRYTYPE"), key=r.get("ID"), publisher=r.get("publisher"),
                         container=r.get("journal") or r.get("booktitle"), volume=r.get("volume"),
                         issue=r.get("number"), pages=r.get("pages"), doi=r.get("doi"), url=r.get("url"))
    elif fmt == "ris":
        for r in rispy.loads(text):
            pages = "-".join(filter(None, [r.get("start_page"), r.get("end_page")]))
            yield record(r.get("title") or r.get("primary_title"), r.get("authors") or r.get("first_authors", []),
                         r.get("year") or r.get("publication_year") or r.get("date"), r["type_of_reference"],
                         key=r.get("id"), publisher=r.get("publisher"), volume=r.get("volume"),
                         container=r.get("journal_name") or r.get("secondary_title") or r.get("alternate_title3"),
                         issue=r.get("number"), pages=pages, doi=r.get("doi"), url=(r.get("urls") or [""])[0])
    elif fmt == "zotero":
        for row in json.loads(text):
            r = row["data"]
            if r.get("itemType") in {"attachment", "note", "annotation"}:
                continue
            yield record(r.get("title"), names(r.get("creators", [])), r.get("date"), r.get("itemType"),
                         zotero=row.get("key"), key=r.get("citationKey"), publisher=r.get("publisher"),
                         container=r.get("publicationTitle") or r.get("bookTitle") or r.get("proceedingsTitle"),
                         volume=r.get("volume"), issue=r.get("issue"), pages=r.get("pages"),
                         doi=r.get("DOI"), url=r.get("url"))
    else:
        data = json.loads(text)
        for r in data if isinstance(data, list) else [data]:
            yield record(r.get("title"), names(r.get("author", [])), r.get("issued"), r.get("type"),
                         key=r.get("citation-key") or r.get("id"), publisher=r.get("publisher"),
                         container=r.get("container-title"), volume=r.get("volume"), issue=r.get("issue"),
                         pages=r.get("page"), doi=r.get("DOI"), url=r.get("URL"))


def person(name):
    if "," in name:
        family, given = name.split(",", 1)
    elif " " in name:
        given, family = name.rsplit(" ", 1)
    else:
        return {"literal": name}
    return {"family": family.strip(), "given": given.strip()}


def convert(r, fmt):
    authors = [s.strip() for s in r["authors"].split(";") if s.strip()]
    bib, ris, _ = KINDS[r["kind"]]
    if fmt == "bib":
        row = dict(ENTRYTYPE=bib, ID=r["key"], title=r["title"], author=" and ".join(authors),
                   year=r["year"], publisher=r["publisher"], volume=r["volume"], number=r["issue"],
                   pages=r["pages"], doi=r["doi"], url=r["url"])
        row["booktitle" if bib in ("incollection", "inproceedings") else "journal"] = r["container"]
    elif fmt == "ris":
        pages = re.split("[-–]+", r["pages"], 1)
        row = dict(type_of_reference=ris, id=r["key"], title=r["title"], authors=authors,
                   year=r["year"], publisher=r["publisher"], secondary_title=r["container"],
                   volume=r["volume"], number=r["issue"], start_page=pages[0],
                   end_page=pages[1] if len(pages) > 1 else "", doi=r["doi"], urls=[r["url"]] if r["url"] else [])
    else:
        row = dict(id=r["key"], type=r["kind"], title=r["title"], author=list(map(person, authors)),
                   publisher=r["publisher"], volume=r["volume"], issue=r["issue"], page=r["pages"],
                   DOI=r["doi"], URL=r["url"])
        row["container-title"] = r["container"]
        if r["year"].isdigit():
            row["issued"] = {"date-parts": [[int(r["year"])]]}
    return {k: v for k, v in row.items() if v}


def main(req):
    fmt = req["format"]
    if "text" in req:
        return [r for r in parse(fmt, req["text"]) if r["title"]]
    rows = [convert(r, fmt) for r in req["records"]]
    if fmt == "bib":
        db = bibtexparser.bibdatabase.BibDatabase()
        db.entries = rows
        return {"text": bibtexparser.dumps(db)}
    if fmt == "ris":
        return {"text": rispy.dumps(rows)}
    if fmt == "json":
        return {"text": json.dumps(rows, ensure_ascii=False, indent=2)}
    if fmt not in STYLES:
        raise ValueError("Unknown citation style")
    import citeproc_styles
    path = Path(citeproc_styles.__file__).parent / "styles" / (fmt + ".csl")
    style = CitationStylesStyle(str(path), validate=False)
    bibliography = CitationStylesBibliography(style, CiteProcJSON(rows), formatter.plain)
    citation = Citation([CitationItem(r["id"]) for r in rows])
    bibliography.register(citation)
    inline = bibliography.cite(citation, lambda _: None)
    bibliography.sort()
    return {"inline": str(inline), "text": "\n\n".join(map(str, bibliography.bibliography()))}


if __name__ == "__main__":
    warnings.simplefilter("ignore", UserWarning)
    json.dump(main(json.load(sys.stdin)), sys.stdout, ensure_ascii=False)
