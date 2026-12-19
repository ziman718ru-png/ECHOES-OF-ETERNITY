#!/usr/bin/env python3
"""Fetch a small, verified subset of Quaternius' CC0 Stylized Nature MegaKit trees."""
from __future__ import annotations

import hashlib
import json
import re
import shutil
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Assets" / "StylizedTrees"
CACHE = Path.home() / ".cache" / "echoes-assets"
ARCHIVE = CACHE / "stylized_nature_megakitstandard.zip"
URL = "https://opengameart.org/sites/default/files/stylized_nature_megakitstandard.zip"
EXPECTED_SHA256 = "298f6732b872e4cf7b30e6e7abf9641c7f6dc6b326df37ac089533ed7e3d58c9"
USER_AGENT = "ECHOESOfEternity/0.3 (CC0 asset fetch; GitHub Actions)"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def fetch_archive() -> None:
    CACHE.mkdir(parents=True, exist_ok=True)
    if ARCHIVE.is_file() and sha256(ARCHIVE) == EXPECTED_SHA256:
        print("Using cached, SHA-256 verified Quaternius archive.")
        return
    ARCHIVE.unlink(missing_ok=True)
    request = urllib.request.Request(URL, headers={"User-Agent": USER_AGENT})
    temporary = ARCHIVE.with_suffix(".download")
    try:
        with urllib.request.urlopen(request, timeout=180) as response, temporary.open("wb") as target:
            while True:
                block = response.read(1024 * 1024)
                if not block:
                    break
                target.write(block)
        actual = sha256(temporary)
        if actual != EXPECTED_SHA256:
            raise RuntimeError(f"Tree pack SHA-256 mismatch: {actual}")
        temporary.replace(ARCHIVE)
    finally:
        temporary.unlink(missing_ok=True)


def safe_member(name: str) -> PurePosixPath:
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or ":" in name:
        raise RuntimeError(f"Unsafe archive member path: {name}")
    return path


def main() -> None:
    fetch_archive()
    selected: list[str] = []
    with zipfile.ZipFile(ARCHIVE) as archive:
        names = archive.namelist()
        candidates = [
            name for name in names
            if name.startswith("glTF/")
            and name.lower().endswith(".gltf")
            and re.search(r"/(?:CommonTree|Pine)_[1-5]\.gltf$", name)
        ]
        preferred = ["CommonTree_1.gltf", "CommonTree_2.gltf", "Pine_1.gltf", "Pine_2.gltf"]
        for basename in preferred:
            match = next((name for name in candidates if name.endswith("/" + basename)), None)
            if match:
                selected.append(match)
        if len(selected) < 2:
            raise RuntimeError("The verified archive did not contain the expected low-poly tree models.")

        required: set[str] = set()
        for model in selected:
            required.add(model)
            document = json.loads(archive.read(model).decode("utf-8"))
            for section in ("buffers", "images"):
                for entry in document.get(section, []):
                    uri = entry.get("uri", "")
                    if not uri or uri.startswith("data:") or "://" in uri:
                        continue
                    member = PurePosixPath(model).parent / PurePosixPath(uri)
                    parts: list[str] = []
                    for part in member.parts:
                        if part in ("", "."):
                            continue
                        if part == "..":
                            if not parts:
                                raise RuntimeError(f"Unsafe dependency in {model}: {uri}")
                            parts.pop()
                        else:
                            parts.append(part)
                    dependency = "/".join(parts)
                    if dependency not in names:
                        raise RuntimeError(f"Missing tree dependency: {dependency}")
                    required.add(dependency)

        if OUT.exists():
            shutil.rmtree(OUT)
        OUT.mkdir(parents=True)
        for member in sorted(required):
            relative = safe_member(member)
            destination = OUT.joinpath(*relative.parts)
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(archive.read(member))
        license_member = next((n for n in names if n.endswith("License_Standard.txt")), None)
        if license_member:
            (OUT / "LICENSE_CC0.txt").write_bytes(archive.read(license_member))

    model_paths = ["res://Assets/StylizedTrees/" + name for name in selected]
    (OUT / "tree_manifest.json").write_text(
        json.dumps({"provider": "Quaternius", "license": "CC0 1.0", "source": "https://quaternius.com/packs/stylizednaturemegakit.html", "trees": model_paths}, indent=2),
        encoding="utf-8",
    )
    (OUT / "CREDITS.txt").write_text(
        "Stylized Nature MegaKit tree models by Quaternius.\n"
        "License: CC0 1.0 (Standard pack).\n"
        "Source: https://quaternius.com/packs/stylizednaturemegakit.html\n",
        encoding="utf-8",
    )
    print("Selected low-poly tree models:")
    for model in model_paths:
        print(" - " + model)


if __name__ == "__main__":
    main()
