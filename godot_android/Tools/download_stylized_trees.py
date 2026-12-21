#!/usr/bin/env python3
"""Fetch the selected textured Quaternius nature models used by KINGDOMS."""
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
CACHE = Path.home() / ".cache" / "kingdoms-assets"
ARCHIVE = CACHE / "stylized_nature_megakitstandard.zip"
URL = "https://opengameart.org/sites/default/files/stylized_nature_megakitstandard.zip"
EXPECTED_SHA256 = "298f6732b872e4cf7b30e6e7abf9641c7f6dc6b326df37ac089533ed7e3d58c9"
USER_AGENT = "KINGDOMS/0.1 (CC0 asset fetch; GitHub Actions)"

TREE_PATTERN = re.compile(r"(?:CommonTree|Pine|Birch|Oak|Willow|DeadTree)", re.IGNORECASE)
FOLIAGE_PATTERN = re.compile(r"(?:grass|flower|bush|fern|clover|plant|mushroom|shrub|weed|foliage)", re.IGNORECASE)


def digest_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def fetch_archive() -> None:
    CACHE.mkdir(parents=True, exist_ok=True)
    if ARCHIVE.is_file() and digest_file(ARCHIVE) == EXPECTED_SHA256:
        return
    request = urllib.request.Request(URL, headers={"User-Agent": USER_AGENT})
    temporary = ARCHIVE.with_suffix(".download")
    try:
        with urllib.request.urlopen(request, timeout=180) as response, temporary.open("wb") as target:
            while True:
                block = response.read(1024 * 1024)
                if not block:
                    break
                target.write(block)
        actual = digest_file(temporary)
        if actual != EXPECTED_SHA256:
            raise RuntimeError(f"Quaternius nature pack SHA-256 mismatch: {actual}")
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
    with zipfile.ZipFile(ARCHIVE) as archive:
        names = archive.namelist()
        candidates = sorted(
            name for name in names
            if name.startswith("glTF/") and name.lower().endswith(".gltf")
        )

        preferred_trees = [
            "CommonTree_1.gltf", "CommonTree_2.gltf", "Pine_1.gltf",
            "Pine_2.gltf", "CommonTree_3.gltf", "CommonTree_4.gltf", "Pine_4.gltf",
        ]
        trees: list[str] = []
        for basename in preferred_trees:
            match = next((name for name in candidates if name.endswith("/" + basename)), None)
            if match:
                trees.append(match)
        if len(trees) < 3:
            trees = [
                name for name in candidates
                if TREE_PATTERN.search(PurePosixPath(name).stem)
            ][:7]

        foliage_preferences = [
            re.compile(r"grass", re.I),
            re.compile(r"fern", re.I),
            re.compile(r"clover", re.I),
            re.compile(r"bush", re.I),
            re.compile(r"plant", re.I),
        ]
        foliage: list[str] = []
        foliage_candidates = [
            name for name in candidates
            if FOLIAGE_PATTERN.search(PurePosixPath(name).stem)
        ]
        for pattern in foliage_preferences:
            match = next((name for name in foliage_candidates if pattern.search(PurePosixPath(name).stem)), None)
            if match and match not in foliage:
                foliage.append(match)
        if not trees or not foliage:
            raise RuntimeError("The Quaternius pack did not contain the expected tree and ground-cover glTF models.")

        selected = trees + foliage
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
                        raise RuntimeError(f"Missing dependency in Quaternius pack: {dependency}")
                    required.add(dependency)

        if OUT.exists():
            shutil.rmtree(OUT)
        OUT.mkdir(parents=True)
        for member in sorted(required):
            relative = safe_member(member)
            destination = OUT.joinpath(*relative.parts)
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(archive.read(member))

        license_member = next((name for name in names if name.endswith("License_Standard.txt")), None)
        if license_member:
            (OUT / "LICENSE_CC0.txt").write_bytes(archive.read(license_member))

    manifest = {
        "provider": "Quaternius",
        "license": "CC0 1.0",
        "source": "https://quaternius.com/packs/stylizednaturemegakit.html",
        "trees": ["res://Assets/StylizedTrees/" + name for name in trees],
        "foliage": ["res://Assets/StylizedTrees/" + name for name in foliage],
    }
    (OUT / "tree_manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    (OUT / "CREDITS.txt").write_text(
        "Stylized Nature MegaKit models by Quaternius.\n"
        "Selected tree and ground-cover glTF models.\n"
        "License: CC0 1.0 Universal.\n"
        "Source: https://quaternius.com/packs/stylizednaturemegakit.html\n",
        encoding="utf-8",
    )
    print(f"KINGDOMS_QUATERNIUS_MODELS_OK trees={len(trees)} foliage={len(foliage)}")


if __name__ == "__main__":
    main()
