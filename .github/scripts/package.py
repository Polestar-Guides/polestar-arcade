#!/usr/bin/env python3
"""Validate Polestar_Arcade.toc and build dist/Polestar_Arcade-<version>.zip + dist/SHA256SUMS."""

import argparse
import hashlib
import os
import re
import sys
import zipfile

ADDON_NAME = "Polestar_Arcade"
TOC_PATH = "Polestar_Arcade.toc"
CHANGELOG_PATH = "CHANGELOG.md"

ROOT_FILES = [
    "Polestar_Arcade.toc",
    "Bindings.xml",
    "LICENSE",
    "CREDITS.md",
    "LICENSE-GPL-3.0.txt",
    "FREEDOOM-COPYING.txt",
    "FREEDOOM-CREDITS.txt",
    "CHANGELOG.md",
]

RUNTIME_DIRS = [
    "src",
    "data",
    "maps",
    "games",
    "tex",
    "snd",
]

EXCLUDED_RELPATHS = {
    "src/FreedoomArcade.toc",
}


def die(msg: str) -> None:
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(1)


def parse_toc(path: str) -> tuple[str, list[str]]:
    if not os.path.isfile(path):
        die(f"missing TOC file: {path}")
    text = open(path, encoding="utf-8").read()
    m = re.search(r"^##\s*Version:\s*(\S+)\s*$", text, re.M)
    if not m:
        die(f"no '## Version:' line found in {path}")
    version = m.group(1)

    files: list[str] = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        files.append(line.replace("\\", "/"))
    if not files:
        die(f"no file entries found in {path}")
    return version, files


def extract_changelog(version: str, path: str = CHANGELOG_PATH) -> str:
    if not os.path.isfile(path):
        die(f"missing changelog file: {path}")
    text = open(path, encoding="utf-8").read()
    pattern = rf"^##\s+v?{re.escape(version)}\b.*?$(.*?)(?=^##\s|\Z)"
    m = re.search(pattern, text, re.M | re.S)
    if not m or not m.group(1).strip():
        die(f"no '## {version}' section found in {path}")
    return m.group(1).strip() + "\n"


def collect_runtime_files() -> list[str]:
    selected: list[str] = []

    for f in ROOT_FILES:
        if not os.path.isfile(f):
            die(f"missing required root file: {f}")
        selected.append(f)

    for top in RUNTIME_DIRS:
        if not os.path.isdir(top):
            die(f"missing required runtime directory: {top}")
        for root, dirs, files in os.walk(top):
            dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d != "__pycache__")
            for name in sorted(files):
                if name.startswith("."):
                    continue
                rel = os.path.relpath(os.path.join(root, name), ".").replace(os.sep, "/")
                if rel in EXCLUDED_RELPATHS:
                    continue
                selected.append(rel)

    return sorted(set(selected))


def main() -> None:
    parser = argparse.ArgumentParser(description="Validate TOC and package Polestar_Arcade zip.")
    parser.add_argument("--expect-version", help="Fail if TOC ## Version does not match this value")
    parser.add_argument("--changelog-out", help="Write the matching CHANGELOG.md section to this path")
    parser.add_argument("--check-only", action="store_true", help="Only validate TOC version and file list")
    parser.add_argument("--out-dir", default="dist", help="Output directory (default: dist)")
    args = parser.parse_args()

    version, toc_files = parse_toc(TOC_PATH)

    if args.expect_version and version != args.expect_version:
        die(f"TOC version '{version}' does not match expected version '{args.expect_version}'")

    missing = [p for p in toc_files if not os.path.isfile(p)]
    if missing:
        die("TOC lists missing file(s):\n  " + "\n  ".join(missing))
    print(f"TOC check OK: {len(toc_files)} files verified (version {version})")

    if args.check_only:
        return

    os.makedirs(args.out_dir, exist_ok=True)

    if args.changelog_out:
        notes = extract_changelog(version)
        os.makedirs(os.path.dirname(args.changelog_out) or ".", exist_ok=True)
        with open(args.changelog_out, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(notes)
        print(f"Wrote changelog section for {version} -> {args.changelog_out}")

    runtime_files = collect_runtime_files()
    zip_name = f"{ADDON_NAME}-{version}.zip"
    zip_path = os.path.join(args.out_dir, zip_name)

    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for rel in runtime_files:
            zf.write(rel, f"{ADDON_NAME}/{rel}")

    with zipfile.ZipFile(zip_path, "r") as zf:
        names = set(zf.namelist())
        missing_in_zip = [p for p in toc_files if f"{ADDON_NAME}/{p}" not in names]
        if missing_in_zip:
            die("zip is missing TOC file(s):\n  " + "\n  ".join(missing_in_zip))

    digest = hashlib.sha256()
    with open(zip_path, "rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            digest.update(chunk)
    sha_path = os.path.join(args.out_dir, "SHA256SUMS")
    with open(sha_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(f"{digest.hexdigest()}  {zip_name}\n")

    size = os.path.getsize(zip_path)
    print(f"Built {zip_path} ({len(runtime_files)} files, {size} bytes)")
    print(f"Wrote {sha_path}")


if __name__ == "__main__":
    main()
