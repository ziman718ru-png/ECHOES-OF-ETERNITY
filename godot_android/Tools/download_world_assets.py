#!/usr/bin/env python3
"""Download and verify the external CC0 assets used by the KINGDOMS world."""
from __future__ import annotations

import hashlib
import json
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
ASSET_DIR = ROOT / "Assets" / "World"
USER_AGENT = "KINGDOMS/0.1 (https://github.com/ziman718ru-png/ECHOES-OF-ETERNITY; game-world assets)"

HOUSE_URL = "https://tevy.dev/models/timber-frame-house/v1/lod1.glb"
HOUSE_SHA256 = "af65b1e616111561edc80ac7ec96bc38c48e0fddc0535020fef2692fca3d156d"
GRASS_URL = "https://ambientcg.com/get?file=Grass001_1K-JPG.zip"
GRASS_SHA256 = "902f447a64171c8099589642d5bf2d1d6e52c40e94d957eb78eae722084b0cfb"
GRASS_FILES = {
    "Grass001_1K-JPG_Color.jpg": "grass_color.jpg",
    "Grass001_1K-JPG_NormalGL.jpg": "grass_normal.jpg",
    "Grass001_1K-JPG_Roughness.jpg": "grass_roughness.jpg",
    "Grass001_1K-JPG_AmbientOcclusion.jpg": "grass_ao.jpg",
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def fetch(url: str, expected_hash: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=180) as response:
        data = response.read()
    actual = sha256(data)
    if actual != expected_hash:
        raise RuntimeError(f"SHA-256 mismatch for {url}: {actual}")
    return data


def main() -> None:
    ASSET_DIR.mkdir(parents=True, exist_ok=True)

    house_data = fetch(HOUSE_URL, HOUSE_SHA256)
    if house_data[:4] != b"glTF":
        raise RuntimeError("The downloaded house is not a binary glTF file.")
    (ASSET_DIR / "timber_house_lod1.glb").write_bytes(house_data)

    grass_archive = fetch(GRASS_URL, GRASS_SHA256)
    with zipfile.ZipFile(__import__("io").BytesIO(grass_archive)) as archive:
        for member_name, destination_name in GRASS_FILES.items():
            matches = [name for name in archive.namelist() if PurePosixPath(name).name == member_name]
            if len(matches) != 1:
                raise RuntimeError(f"Expected one {member_name} in ambientCG archive.")
            member = PurePosixPath(matches[0])
            if member.is_absolute() or ".." in member.parts:
                raise RuntimeError("Unsafe path in ambientCG archive.")
            data = archive.read(matches[0])
            if not data.startswith(b"\xff\xd8"):
                raise RuntimeError(f"{member_name} is not a JPEG image.")
            (ASSET_DIR / destination_name).write_bytes(data)

    (ASSET_DIR / "CREDITS.txt").write_text(
        "KINGDOMS WORLD ASSET CREDITS\n"
        "Nature models: Quaternius Stylized Nature MegaKit, CC0 1.0.\n"
        "https://quaternius.com/packs/stylizednaturemegakit.html\n"
        "Village house: tevy Timber-Framed House v1 LOD1, CC0 1.0.\n"
        "https://tevy.dev/models/timber-frame-house\n"
        "Ground PBR: ambientCG Grass001 1K-JPG, CC0 1.0.\n"
        "https://ambientcg.com/view?id=Grass001\n",
        encoding="utf-8",
    )
    manifest = {
        "world_size_m": 100,
        "creek_patch_m": [9, 9],
        "creek_center_distance_m": 10,
        "house": "tevy timber-frame-house v1 LOD1",
        "tree_models": "Quaternius Stylized Nature MegaKit",
        "ground_texture": "ambientCG Grass001 1K-JPG",
        "license": "CC0 1.0",
    }
    (ASSET_DIR / "world_assets.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print("KINGDOMS_WORLD_ASSETS_OK")


if __name__ == "__main__":
    main()
