#!/usr/bin/env python3
"""Upload a release zip to CurseForge.

Usage:
  python3 .github/scripts/publish_curseforge.py <zip> <version> <changelog_file> [release|beta|alpha]

Environment:
  CF_API_TOKEN      CurseForge API token
  CF_PROJECT_ID     CurseForge numeric project ID
  CF_GAME_VERSIONS  Optional comma-separated WoW game version names to tag (default: from Polestar_Arcade.toc)
"""

import json
import os
import re
import sys
import urllib.error
import urllib.request
import uuid

API = "https://wow.curseforge.com/api"
TOC_PATH = "Polestar_Arcade.toc"


def die(msg: str) -> None:
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(1)


def request(method: str, path: str, token: str, body: bytes | None = None, content_type: str | None = None):
    req = urllib.request.Request(API + path, data=body, method=method)
    req.add_header("X-Api-Token", token)
    req.add_header("User-Agent", "PolestarArcade-publisher")
    if content_type:
        req.add_header("Content-Type", content_type)
    try:
        with urllib.request.urlopen(req, timeout=300) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        detail = err.read().decode("utf-8", errors="replace")[:500]
        die(f"{method} {path} -> HTTP {err.code}: {detail}")


def interface_versions(toc_path: str = TOC_PATH) -> list[str]:
    toc = open(toc_path, encoding="utf-8").read()
    m = re.search(r"^##\s*Interface:\s*(.+)$", toc, re.M)
    if not m:
        die(f"no '## Interface:' line found in {toc_path}")
    names: list[str] = []
    for part in m.group(1).split(","):
        part = part.strip()
        if not part:
            continue
        n = int(part)
        names.append(f"{n // 10000}.{(n // 100) % 100}.{n % 100}")
    if not names:
        die(f"empty '## Interface:' line in {toc_path}")
    return names


def multipart(fields: dict[str, str], file_field: str, file_path: str) -> tuple[bytes, str]:
    boundary = uuid.uuid4().hex
    parts: list[bytes] = []
    for name, value in fields.items():
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode("utf-8")
        )
    with open(file_path, "rb") as fh:
        data = fh.read()
    filename = os.path.basename(file_path)
    parts.append(
        (
            f'--{boundary}\r\nContent-Disposition: form-data; name="{file_field}"; '
            f'filename="{filename}"\r\nContent-Type: application/zip\r\n\r\n'
        ).encode("utf-8")
        + data
        + b"\r\n"
    )
    parts.append(f"--{boundary}--\r\n".encode("utf-8"))
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def main() -> None:
    if len(sys.argv) < 4:
        die(__doc__)
    zip_path, version, changelog_file = sys.argv[1], sys.argv[2], sys.argv[3]
    release_type = sys.argv[4] if len(sys.argv) > 4 else "release"

    token = os.environ.get("CF_API_TOKEN", "").strip()
    project = os.environ.get("CF_PROJECT_ID", "").strip()
    if not token:
        die("CF_API_TOKEN is not set")
    if not project:
        die("CF_PROJECT_ID is not set")
    if not os.path.isfile(zip_path):
        die(f"zip not found: {zip_path}")
    if not os.path.isfile(changelog_file):
        die(f"changelog file not found: {changelog_file}")

    changelog_text = open(changelog_file, encoding="utf-8").read().strip()
    if not changelog_text:
        die(f"changelog file is empty: {changelog_file}")

    override = [v.strip() for v in os.environ.get("CF_GAME_VERSIONS", "").split(",") if v.strip()]
    wanted = override or interface_versions()

    known = request("GET", "/game/versions", token)
    ids: list[int] = []
    for name in wanted:
        matches = [v["id"] for v in known if v.get("name") == name]
        if matches:
            ids.append(matches[0])
            print(f"game version {name} -> id {matches[0]}")
        else:
            print(f"warning: CurseForge has no game version named {name}; skipping it")

    if not ids:
        die(
            f"none of the requested game versions {wanted} matched CurseForge /api/game/versions; "
            "update Polestar_Arcade.toc ## Interface or set CF_GAME_VERSIONS"
        )

    metadata = {
        "changelog": changelog_text,
        "changelogType": "markdown",
        "displayName": f"Polestar Arcade {version}",
        "gameVersions": ids,
        "releaseType": release_type,
        # Polestar Arcade runs inside Polestar: the CurseForge app installs Polestar with it.
        "relations": {"projects": [{"slug": "polestar", "type": "requiredDependency"}]},
    }
    body, ctype = multipart({"metadata": json.dumps(metadata)}, "file", zip_path)
    result = request("POST", f"/projects/{project}/upload-file", token, body, ctype)
    print(f"uploaded {zip_path} as CurseForge file id {result.get('id')}")


if __name__ == "__main__":
    main()
