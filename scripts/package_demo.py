"""Package only the tested, self-contained workbench for static hosting."""

from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED


ROOT = Path(__file__).resolve().parents[1]
OFFLINE = ROOT / "_build/offline/PackLedger.html"
SITE = ROOT / "_build/site"


def package():
    html = OFFLINE.read_bytes()
    if not all(marker in html for marker in (
        b"default-src 'none'", b"MoonBit Core", b"MIT License",
        b'./PackLedger.zip', b"orders/verified", b"inventory/counted",
    )):
        raise ValueError("Build the complete workbench with node web/build.mjs first")
    SITE.mkdir(parents=True, exist_ok=True)
    (SITE / "index.html").write_bytes(html)
    (SITE / ".nojekyll").write_bytes(b"")
    # No timestamp, directory walk or inclusion of adjacent files.
    entry = ZipInfo(OFFLINE.name)
    entry.create_system = 3
    entry.external_attr = 0o100644 << 16
    archive = SITE / "PackLedger.zip"
    with ZipFile(archive, "w") as bundle:
        bundle.writestr(entry, html, compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(archive) as bundle:
        if bundle.namelist() != [OFFLINE.name] or bundle.read(OFFLINE.name) != html:
            raise ValueError("Offline archive differs from the verified page")
    if {file.name for file in SITE.iterdir()} != {".nojekyll", "index.html", archive.name}:
        raise ValueError("Found unrelated files in the static site location")
    print(f"Verified {archive.name} with one standalone page ({len(html)} bytes).")


if __name__ == "__main__":
    package()
