"""Build-time arm64 and host-dependency gate. No tools needed on the reader's Mac."""
import re
import subprocess
import sys
from pathlib import Path


def verify(root, relocate=False):
    root = root.resolve(strict=True)
    files = [root / "bin/python"]
    for item in root.rglob("*"):
        if item.is_symlink() and not item.resolve(strict=True).is_relative_to(root):
            raise ValueError(f"Link outside Manim: {item}")
        if item.suffix in {".so", ".dylib"}:
            files.append(item)
    out = subprocess.check_output(["/usr/bin/otool", "-arch", "arm64", "-l", *files], text=True)
    current = None
    command = None
    checked = set()
    stale = {}
    for line in out.splitlines():
        if line.startswith("/"):
            current = Path(line.removesuffix(":").removesuffix(" (architecture arm64)"))
        elif line.strip().startswith("cmd LC_"):
            command = line.strip().split()[1]
        elif match := re.fullmatch(r"\s*minos (\d+(?:\.\d+)*)", line):
            if float(".".join(match[1].split(".")[:2])) > 14:
                raise ValueError(f"{current} requires macOS {match[1]}")
            checked.add(current)
        elif match := re.fullmatch(r"\s*(?:name|path) (.+) \(offset \d+\)", line):
            link = match[1]
            # Wheel IDs such as /DLC/av/... are identities, not file lookups.
            if command == "LC_ID_DYLIB":
                continue
            if relocate and command == "LC_RPATH" and link.startswith("/") and not link.startswith(("/usr/lib/", "/System/")):
                stale.setdefault(current, []).extend(["-delete_rpath", link])
                continue
            if link != "@loader_path" and not link.startswith(("/usr/lib/", "/System/Library/", "@rpath/", "@loader_path/", "@executable_path/")):
                raise ValueError(f"{current} has a nonportable link: {link}")
            if link.startswith("@loader_path/"):
                target = current.parent / link.removeprefix("@loader_path/")
                if not target.resolve(strict=True).is_relative_to(root):
                    raise ValueError(f"{current} points outside the bundle")
    if set(files) - checked:
        raise ValueError(f"Missing arm64 build metadata: {list(set(files)-checked)[:3]}")
    if stale:
        for binary, args in stale.items():
            subprocess.run(["install_name_tool", *args, binary], check=True)
            subprocess.run(["codesign", "-fs", "-", binary], check=True)
        return verify(root)
    print(f"Verified {len(files)} Manim Mach-O files for arm64, deployment target and local paths.")


if __name__ == "__main__":
    verify(Path(sys.argv[1]), "--relocate" in sys.argv)
