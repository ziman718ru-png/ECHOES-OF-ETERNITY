#!/usr/bin/env python3
"""Fetch a verified CC0 subset of Quaternius Stylized Nature MegaKit for Android.

Pine_3 is intentionally excluded because its canopy is sparse and reads as
a dead/bare tree in the game's camera view.
"""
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
USER_AGENT = "ECHOESOfEternity/0.4 (CC0 asset fetch; GitHub Actions)"

TREE_PATTERN = re.compile(r"(?:CommonTree|Pine|Birch|Oak|Willow|DeadTree)", re.IGNORECASE)
FOLIAGE_PATTERN = re.compile(
    r"(?:grass|flower|bush|fern|clover|plant|mushroom|shrub|weed|foliage)",
    re.IGNORECASE,
)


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


def choose_models(names: list[str]) -> tuple[list[str], list[str]]:
    candidates = sorted(
        name for name in names
        if name.startswith("glTF/") and name.lower().endswith(".gltf")
    )

    preferred_trees = [
        "CommonTree_1.gltf", "CommonTree_2.gltf",
        "Pine_1.gltf", "Pine_2.gltf",
        "CommonTree_3.gltf",
        "CommonTree_4.gltf", "Pine_4.gltf",
        "CommonTree_5.gltf", "Pine_5.gltf",
    ]
    trees: list[str] = []
    for basename in preferred_trees:
        match = next((name for name in candidates if name.endswith("/" + basename)), None)
        if match and match not in trees:
            trees.append(match)
    if len(trees) < 2:
        for name in candidates:
            if TREE_PATTERN.search(PurePosixPath(name).stem) and name not in trees:
                trees.append(name)
            if len(trees) >= 4:
                break
    if len(trees) < 2:
        raise RuntimeError("The verified archive did not contain at least two expected stylized tree models.")

    foliage_candidates = [
        name for name in candidates
        if FOLIAGE_PATTERN.search(PurePosixPath(name).stem)
    ]
    foliage: list[str] = []
    # Prefer different types so the forest floor is not filled with one repeated clump.
    category_patterns = [
        re.compile(r"grass", re.I),
        re.compile(r"flower", re.I),
        re.compile(r"bush", re.I),
        re.compile(r"fern", re.I),
        re.compile(r"clover", re.I),
        re.compile(r"mushroom", re.I),
        re.compile(r"plant", re.I),
        re.compile(r"shrub", re.I),
    ]
    for pattern in category_patterns:
        match = next((name for name in foliage_candidates if pattern.search(PurePosixPath(name).stem)), None)
        if match and match not in foliage:
            foliage.append(match)
    for name in foliage_candidates:
        if name not in foliage:
            foliage.append(name)
        if len(foliage) >= 10:
            break
    if not foliage:
        raise RuntimeError("The verified archive contains no glTF grass/plant/flower models.")

    return trees[:8], foliage[:10]


def main() -> None:
    fetch_archive()
    with zipfile.ZipFile(ARCHIVE) as archive:
        names = archive.namelist()
        selected_trees, selected_foliage = choose_models(names)
        selected = selected_trees + selected_foliage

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
                        raise RuntimeError(f"Missing model dependency: {dependency}")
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

    tree_paths = ["res://Assets/StylizedTrees/" + name for name in selected_trees]
    foliage_paths = ["res://Assets/StylizedTrees/" + name for name in selected_foliage]
    manifest = {
        "provider": "Quaternius",
        "license": "CC0 1.0",
        "source": "https://quaternius.com/packs/stylizednaturemegakit.html",
        "trees": tree_paths,
        "foliage": foliage_paths,
    }
    (OUT / "tree_manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    (OUT / "CREDITS.txt").write_text(
        "Stylized Nature MegaKit models by Quaternius.\n"
        "Includes selected tree, grass, flower, bush and plant glTF models.\n"
        "License: CC0 1.0 (Standard pack).\n"
        "Source: https://quaternius.com/packs/stylizednaturemegakit.html\n",
        encoding="utf-8",
    )
    print(f"Selected {len(tree_paths)} Quaternius tree models:")
    for model in tree_paths:
        print(" - " + model)
    print(f"Selected {len(foliage_paths)} Quaternius ground-cover and plant models:")
    for model in foliage_paths:
        print(" - " + model)


if __name__ == "__main__":
    main()
