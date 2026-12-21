#!/usr/bin/env python3
"""Download and verify the CC0 assets used by the KINGDOMS starter world.

Sources:
- Quaternius Stylized Nature MegaKit Standard (CC0 1.0)
- ambientCG Grass001 1K JPG (CC0 1.0)
- Quaternius Fantasy House (CC0 1.0)
"""
from __future__ import annotations

import hashlib
import shutil
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORLD = ROOT / "Assets" / "World"
CACHE = Path.home() / ".cache" / "kingdoms-world"

AMBIENT_URL = "https://ambientcg.com/get?file=Grass001_1K-JPG.zip"
AMBIENT_SHA256 = "902f447a64171c8099589642d5bf2d1d6e52c40e94d957eb78eae722084b0cfb"
HOUSE_SHA256 = "39b9d7d4c85e170f64d066a3f762ab88689a614c270e95c52927908fb52fa36a"
USER_AGENT = "KINGDOMS-World-Assets/1.0 (CC0 asset integration)"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def fetch(url: str, destination: Path, expected_sha256: str) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.is_file() and sha256(destination) == expected_sha256:
        print(f"Verified cached {destination.name}")
        return
    temporary = destination.with_suffix(destination.suffix + ".download")
    temporary.unlink(missing_ok=True)
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(request, timeout=180) as response, temporary.open("wb") as target:
            shutil.copyfileobj(response, target, length=1024 * 1024)
        actual = sha256(temporary)
        if actual != expected_sha256:
            raise RuntimeError(
                f"SHA-256 mismatch for {destination.name}: expected {expected_sha256}, got {actual}"
            )
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)


def install_ambientcg_textures() -> None:
    WORLD.mkdir(parents=True, exist_ok=True)
    required = {
        "Grass001_1K-JPG_Color.jpg": "grass_color.jpg",
        "Grass001_1K-JPG_NormalGL.jpg": "grass_normal.jpg",
        "Grass001_1K-JPG_Roughness.jpg": "grass_roughness.jpg",
        "Grass001_1K-JPG_AmbientOcclusion.jpg": "grass_ao.jpg",
    }

    # The CC0 ambientCG maps are checked into the repository so the Windows
    # runner does not depend on ambientCG being reachable during every build.
    bundled = [WORLD / output for output in required.values()]
    if all(
        target.is_file()
        and target.stat().st_size > 1000
        and target.read_bytes()[:3] == b"\xff\xd8\xff"
        for target in bundled
    ):
        for target in bundled:
            print(f"Using bundled ambientCG CC0 texture: {target.name} ({target.stat().st_size} bytes)")
        return

    archive = CACHE / "Grass001_1K-JPG.zip"
    fetch(AMBIENT_URL, archive, AMBIENT_SHA256)
    with zipfile.ZipFile(archive) as source:
        for original, output in required.items():
            data = source.read(original)
            if len(data) < 1000 or data[:3] != b"\xff\xd8\xff":
                raise RuntimeError(f"AmbientCG texture looks truncated or invalid: {original}")
            target = WORLD / output
            if not target.is_file() or sha256(target) != hashlib.sha256(data).hexdigest():
                target.write_bytes(data)
            print(f"Installed ambientCG texture: {output} ({len(data)} bytes)")


def install_house() -> None:
    # Keep the model in the repository instead of downloading it during CI.
    # This avoids external CDN 403/rate-limit failures and makes builds reproducible.
    house = WORLD / "quaternius_fantasy_house.glb"
    if not house.is_file():
        raise FileNotFoundError(
            f"Bundled CC0 house model is missing from the checkout: {house}"
        )
    actual = sha256(house)
    if actual != HOUSE_SHA256:
        raise RuntimeError(
            f"Bundled house SHA-256 mismatch: expected {HOUSE_SHA256}, got {actual}"
        )
    with house.open("rb") as source:
        if source.read(4) != b"glTF":
            raise RuntimeError("The Quaternius wooden house is not a valid binary glTF (GLB).")
    print(f"Verified bundled CC0 Quaternius wooden house ({house.stat().st_size} bytes, SHA-256 OK)")


def install_trees_and_grass_models() -> None:
    helper = ROOT / "Tools" / "download_stylized_trees.py"
    if not helper.is_file():
        raise FileNotFoundError(helper)
    subprocess.run([sys.executable, str(helper)], check=True)
    manifest = ROOT / "Assets" / "StylizedTrees" / "tree_manifest.json"
    if not manifest.is_file():
        raise RuntimeError("Quaternius tree manifest was not produced.")
    print("Installed verified Quaternius stylized trees and foliage.")


def write_credits() -> None:
    WORLD.mkdir(parents=True, exist_ok=True)
    credits = WORLD / "CREDITS.txt"
    credits.write_text(
        "KINGDOMS starter world assets\n\n"
        "Trees, grass clumps, bushes and foliage: Quaternius Stylized Nature MegaKit Standard.\n"
        "License: CC0 1.0 Universal.\n"
        "Source: https://quaternius.com/packs/stylizednaturemegakit.html\n\n"
        "Ground PBR textures: ambientCG Grass001 1K JPG.\n"
        "License: CC0 1.0 Universal.\n"
        "Source: https://ambientcg.com/view?id=Grass001\n\n"
        "Village house: Quaternius Fantasy House.\n"
        "License: CC0 1.0 Universal.\n"
        "Source: https://poly.pizza/m/dcPho4SUA3\n",
        encoding="utf-8",
    )


def main() -> None:
    CACHE.mkdir(parents=True, exist_ok=True)
    install_trees_and_grass_models()
    install_ambientcg_textures()
    install_house()
    write_credits()
    print("KINGDOMS_WORLD_ASSETS_OK")


if __name__ == "__main__":
    main()
