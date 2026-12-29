"""One conservative serialization per modern draft, without reference access."""

import re

from scientific import consistent, notation
from structure_review import delimiters


GREEK = re.compile(
    r"(?<!\\)_\{(\\(?:alpha|beta|gamma|delta|epsilon|zeta|eta|theta|iota|kappa|lambda|mu|nu|xi|"
    r"pi|rho|sigma|tau|upsilon|phi|chi|psi|omega|Gamma|Delta|Theta|Lambda|Xi|Pi|Sigma|"
    r"Upsilon|Phi|Psi|Omega))\}(?![a-zA-Z])"
)
ARRAY = re.compile(r"\\begin\{array\}\s*\{\s*[lcr]\s*\}\s*\{(.+)\}\s*\\end\{array\}")


def serialize(draft):
    if not consistent(draft) or not delimiters(draft):
        return draft
    # Remove only a one-entry alignment shell. Leave actual arrays alone.
    match = ARRAY.fullmatch(draft)
    if match and not re.search(r"&|\\\\|\\(?:begin|end|hline|multicolumn)\b", match[1]):
        inner = notation(match[1], "display")
        if inner and delimiters(inner) and not match[1].strip().endswith((",", ".", ";")):
            return inner
    if re.search(r"\\(?:begin|text\w*|mathrm|operatorname|i{1,3}nt|sum|prod|lim|bigcup|bigcap)(?![A-Za-z])", draft):
        return draft
    text = GREEK.sub(r"_\1", draft)
    # Only remove paired auto-sizing around flat lists of ordinary atoms.
    # Do not touch fractions, powers, asymmetric delimiters or nested lists.
    pair = re.fullmatch(r"\\left\(\s*([a-zA-Z0-9_,\s\\]+)\s*\\right\)(.*)", text)
    if (pair and "," in pair[1] and all(p.strip() for p in pair[1].split(","))
            and not re.search(r"\\(?:frac|sqrt|left|right|middle|big|over|under)", pair[1]+pair[2])):
        text = "(" + pair[1].strip() + ")" + pair[2]
    return text if consistent(text) and delimiters(text) else draft
