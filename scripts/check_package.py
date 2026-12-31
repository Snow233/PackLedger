"""Compile the documented examples from a fresh archive or the public registry."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
MODULE = "Snow233/packledger"


def run(directory, *args):
    return subprocess.run(
        args, cwd=directory, check=True, stdout=subprocess.PIPE, text=True
    ).stdout


def block(source, language):
    pattern = r"^```" + re.escape(language) + r"\n(.*?)^```$"
    matches = re.findall(pattern, source, flags=re.MULTILINE | re.DOTALL)
    if len(matches) != 1:
        raise ValueError(f"Expected one {language} block, got {len(matches)}")
    return matches[0]


def package(workspace):
    """Build from a fresh copy of the tracked source, excluding repository metadata."""
    tracked = run(ROOT, "git", "ls-files", "-z").split("\0")
    names = {name for name in tracked if name and not name.startswith(".")}
    source = workspace / "source"
    for name in sorted(names):
        path = ROOT / name
        if path.is_symlink() or not path.is_file():
            raise ValueError(f"Not a regular source file: {name}")
        dest = source / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, dest)
    run(source, "moon", "package", "--frozen")
    archive, = (source / "_build/publish").glob("*.zip")
    library = workspace / "library"
    with ZipFile(archive) as bundle:
        members = bundle.namelist()
        if len(members) != len(names) or set(members) != names:
            raise ValueError(f"Archive differs from tracked files: {set(members) ^ names}")
        for name in members:
            if bundle.read(name) != (source / name).read_bytes():
                raise ValueError(f"Unexpected content for {name}")
        bundle.extractall(library)
    print(f"Verified {len(names)} files in {archive.name}", flush=True)
    return library


def write_examples(client, library):
    instructions = (library / "README.md").read_text(encoding="utf-8")
    options = (library / "options/README.md").read_text(encoding="utf-8")
    sheets = (library / "sheets/README.md").read_text(encoding="utf-8")
    for package_dir, doc, filename in [
        (client / "cmd/main", instructions, "main.mbt"),
        (client / "comparison", options, "example_test.mbt"),
        (client / "loading", sheets, "example_test.mbt"),
    ]:
        package_dir.mkdir(parents=True, exist_ok=True)
        (package_dir / "moon.pkg").write_text(block(doc, "moonbit-package"), encoding="utf-8")
        (package_dir / filename).write_text(block(doc, "mbt"), encoding="utf-8")
    # Reuse the installation from the quick start for the longer worked example.
    walkthrough = (library / "docs/walkthrough.md").read_text(encoding="utf-8")
    package_dir = client / "walkthrough"
    package_dir.mkdir()
    (package_dir / "moon.pkg").write_text(
        'import { "Snow233/packledger", } for "test"\n', encoding="utf-8"
    )
    (package_dir / "example_test.mbt").write_text(block(walkthrough, "mbt"), encoding="utf-8")
    return block(instructions, "text").strip()


def verify(workspace, registry):
    client = workspace / "consumer"
    client.mkdir()
    manifest = client / "moon.mod"
    manifest.write_text('name = "example/packdemo"\nversion = "0.1.0"\n')
    version = re.search(r'^version\s*=\s*"([^"]+)"', (ROOT / "moon.mod").read_text(), re.M)[1]
    dependency = f"{MODULE}@{version}"
    if registry:
        run(client, "moon", "add", dependency)
        library = ROOT
    else:
        library = package(workspace)
        with manifest.open("a") as handle:
            handle.write(f'import {{ "{dependency}", }}\n')
        run(workspace, "moon", "work", "init", "library", "consumer")
    expected = write_examples(client, library)
    for backend in ("wasm", "wasm-gc", "js", "native"):
        actual = run(client, "moon", "run", "cmd/main", "--target", backend).strip()
        if actual != expected:
            raise ValueError(f"{backend}: expected {expected!r}, got {actual!r}")
        print(f"{backend} consumer: {actual}", flush=True)
    for suite in ("comparison", "loading", "walkthrough"):
        tests = run(client, "moon", "test", suite, "--target", "all", "--deny-warn")
        if tests.count("passed: 1, failed: 0") != 4:
            raise ValueError(f"Expected the {suite} test on all four backends.\n{tests}")
    print(f"All four documented examples passed on all four backends with {dependency}.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", action="store_true", help="Install the released version with moon add")
    with TemporaryDirectory(prefix="packledger-example-") as directory:
        verify(Path(directory), parser.parse_args().registry)
