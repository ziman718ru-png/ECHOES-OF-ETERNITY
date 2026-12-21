#!/usr/bin/env python3
"""Download and verify the CC0 assets used by the KINGDOMS starter world.

Sources:
- Quaternius Stylized Nature MegaKit Standard (CC0 1.0)
- ambientCG Grass001 1K JPG (CC0 1.0)
- Quaternius Fantasy House (CC0 1.0)
"""
from __future__ import annotations

import hashlib
import json
from io import BytesIO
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
ELF_TOYMAKER_URL = "https://grab3d.com/dl/elf-toymaker-rigged/elf-toymaker-rigged.glb"
ELF_TOYMAKER_SHA256 = "688728d61e9a63577b802d6723cb6c3dc6ed754bc5a6fa21a3a50b9620e20f32"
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


def _git_blob_sha1(data: bytes) -> str:
    header = f"blob {len(data)}\0".encode("ascii")
    return hashlib.sha1(header + data).hexdigest()


def install_quaternius_interior_assets() -> None:
    # Original CC0 source files fetched from a fixed public Git commit.
    source_root = (
        "https://raw.githubusercontent.com/psqd12137-sudo/dream-channel/"
        "3d1f3c91810ac6b73146971d7d6297b12c8f3244/"
    )
    assets = [
        ("godot/assets/quaternius/ultimate_house_interior/Bed_Single.fbx", "Assets/HouseInterior/Bed_Single.fbx", "e58cd1aa51ca7cccd08408124a7c295ea929992b"),
        ("godot/assets/quaternius/ultimate_house_interior/Bookshelf.fbx", "Assets/HouseInterior/Bookshelf.fbx", "e3ac252d47266cf588fe579e2e14fefa8f7040d8"),
        ("godot/assets/quaternius/ultimate_house_interior/Chair_2.fbx", "Assets/HouseInterior/Chair_2.fbx", "30aa629e634323e9d71bb1f3b42af624b2e8b10d"),
        ("godot/assets/quaternius/ultimate_house_interior/Couch_Medium1.fbx", "Assets/HouseInterior/Couch_Medium1.fbx", "e7185bdb3463dbb628273ce4992f76d9d61abdb5"),
        ("godot/assets/quaternius/ultimate_house_interior/Door_3.fbx", "Assets/HouseInterior/Door_3.fbx", "5b8d965839d4f545cf69802b9ac133d1025cf4be"),
        ("godot/assets/quaternius/ultimate_house_interior/Fireplace.fbx", "Assets/HouseInterior/Fireplace.fbx", "c1e8fff1695e381b03792903f945b081623af8e3"),
        ("godot/assets/quaternius/ultimate_house_interior/Houseplant_3.fbx", "Assets/HouseInterior/Houseplant_3.fbx", "c94ad6cdec4ae761a8dd75cebae2481dbf3010d6"),
        ("godot/assets/quaternius/ultimate_house_interior/Kitchen_Fridge.fbx", "Assets/HouseInterior/Kitchen_Fridge.fbx", "72066881770fd29148f71c28227acd1c0d1f47a8"),
        ("godot/assets/quaternius/ultimate_house_interior/Kitchen_Oven.fbx", "Assets/HouseInterior/Kitchen_Oven.fbx", "5010dc694875eba14c4c5ff1a5e5d38d02ede83a"),
        ("godot/assets/quaternius/ultimate_house_interior/Light_Chandelier.fbx", "Assets/HouseInterior/Light_Chandelier.fbx", "f62ccdd7898f94dd2e72116953ee4b6253ba5b58"),
        ("godot/assets/quaternius/ultimate_house_interior/Table_RoundLarge.fbx", "Assets/HouseInterior/Table_RoundLarge.fbx", "05ed8404cd60404a97a77f6fe7fdaf11784fde79"),
        ("godot/assets/quaternius/ultimate_house_interior/Window_Round1.fbx", "Assets/HouseInterior/Window_Round1.fbx", "d422bacfaf88e1433d2e72e17f4eb3971774c819"),
        ("godot/assets/quaternius/ultimate_house_interior/LICENSE.txt", "Assets/HouseInterior/LICENSE.txt", "8c970d5802e15f7c3f9499181d6aea0caaf5a090"),
        ("godot/assets/quaternius/ultimate_house_interior/SOURCE.md", "Assets/HouseInterior/SOURCE.md", "4e525fd530e68a42d790decbaa6a4e659789690b"),
    ]

    for source_path, destination_path, expected_git_sha in assets:
        destination = ROOT / destination_path
        if destination.is_file():
            existing = destination.read_bytes()
            if _git_blob_sha1(existing) == expected_git_sha:
                continue
        request = urllib.request.Request(
            source_root + source_path,
            headers={"User-Agent": USER_AGENT},
        )
        with urllib.request.urlopen(request, timeout=180) as response:
            data = response.read()
        actual_git_sha = _git_blob_sha1(data)
        if actual_git_sha != expected_git_sha:
            raise RuntimeError(
                f"Quaternius asset verification failed for {source_path}: "
                f"expected Git blob {expected_git_sha}, got {actual_git_sha}"
            )
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        print(f"Installed verified Quaternius CC0 asset: {destination_path} ({len(data)} bytes)")

def install_grab3d_elf_toymaker() -> None:
    # High-detail CC0 character from Grab3D. The rigged GLB has embedded PBR
    # maps and walk/run clips; its SHA-256 is pinned for reproducible builds.
    destination = ROOT / "Assets" / "Villagers" / "Elf_Toymaker_Rigged.glb"
    fetch(ELF_TOYMAKER_URL, destination, ELF_TOYMAKER_SHA256)

    data = destination.read_bytes()
    if len(data) < 10_000_000 or data[:4] != b"glTF":
        raise RuntimeError("The Grab3D resident is not a valid high-detail GLB.")
    declared_size = int.from_bytes(data[8:12], "little")
    json_size = int.from_bytes(data[12:16], "little")
    if declared_size != len(data) or 20 + json_size > len(data):
        raise RuntimeError("The Grab3D resident GLB is truncated or malformed.")

    gltf = json.loads(data[20:20 + json_size].decode("utf-8").rstrip("\\x00 \\t\\r\\n"))
    animation_names = {
        str(animation.get("name", "")).lower()
        for animation in gltf.get("animations", [])
    }
    if not {"walk", "run"}.issubset(animation_names):
        raise RuntimeError(
            f"The Grab3D resident is missing walk/run clips: {sorted(animation_names)}"
        )
    if not gltf.get("skins") or not gltf.get("images") or not gltf.get("materials"):
        raise RuntimeError("The Grab3D resident is missing its rig or embedded PBR textures.")
    print(
        f"Verified high-detail Grab3D CC0 resident ({len(data)} bytes, "
        f"SHA-256 OK, animations: {', '.join(sorted(animation_names))})."
    )


def install_mint_medieval_interior() -> None:
    # Complete furnished medieval room from Mint. The GLB is publicly hosted
    # and released under CC0 1.0; it includes its three texture maps.
    url = "https://cdn.mint.gg/owned-artifacts/13c594d67631947ab4e56ee6659f6a49b80bf9b1dedbd100c29353ceb634a0e2"
    destination = ROOT / "Assets" / "HouseInterior" / "Medieval_Tavern_Interior.glb"
    destination.parent.mkdir(parents=True, exist_ok=True)

    def valid_glb(path: Path) -> bool:
        if not path.is_file() or path.stat().st_size < 500_000 or path.stat().st_size > 10_000_000:
            return False
        with path.open("rb") as stream:
            header = stream.read(12)
        return (
            len(header) == 12
            and header[:4] == b"glTF"
            and int.from_bytes(header[8:12], "little") == path.stat().st_size
        )

    if valid_glb(destination):
        print(f"Using cached Mint CC0 medieval interior: {destination.name}")
        return

    temporary = destination.with_suffix(".glb.download")
    temporary.unlink(missing_ok=True)
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "model/gltf-binary,application/octet-stream,*/*",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=180) as response, temporary.open("wb") as target:
            shutil.copyfileobj(response, target, length=1024 * 1024)
        if not valid_glb(temporary):
            raise RuntimeError("Mint medieval interior download is not a complete valid GLB.")
        digest = sha256(temporary)
        temporary.replace(destination)
        print(
            f"Installed Mint CC0 medieval interior: {destination.name} "
            f"({destination.stat().st_size} bytes, SHA-256 {digest})"
        )
    finally:
        temporary.unlink(missing_ok=True)


def install_interior_pbr_textures() -> None:
    # AmbientCG textures are CC0 and are installed as real PBR maps, not generated colors.
    packs = [
        ("WoodFloor001", "wood"),
        ("Plaster007", "wall"),
    ]
    output_root = ROOT / "Assets" / "HouseInterior"
    output_root.mkdir(parents=True, exist_ok=True)
    for asset_id, prefix in packs:
        archive_name = f"{asset_id}_1K-JPG.zip"
        request = urllib.request.Request(
            f"https://ambientcg.com/get?file={archive_name}",
            headers={"User-Agent": USER_AGENT},
        )
        with urllib.request.urlopen(request, timeout=180) as response:
            archive_data = response.read()
        with zipfile.ZipFile(BytesIO(archive_data)) as archive:
            members = archive.namelist()
            map_types = {
                "Color": "color",
                "NormalGL": "normal",
                "Roughness": "roughness",
                "AmbientOcclusion": "ao",
            }
            installed = set()
            for member in members:
                leaf = Path(member).name
                for suffix, map_name in map_types.items():
                    if leaf == f"{asset_id}_1K-JPG_{suffix}.jpg":
                        data = archive.read(member)
                        if len(data) < 1000 or data[:3] != b"\xff\xd8\xff":
                            raise RuntimeError(f"Invalid ambientCG JPG map: {member}")
                        (output_root / f"interior_{prefix}_{map_name}.jpg").write_bytes(data)
                        installed.add(map_name)
            if not {"color", "normal", "roughness"}.issubset(installed):
                raise RuntimeError(
                    f"AmbientCG {asset_id} did not provide the required color/normal/roughness maps: {sorted(installed)}"
                )
        print(f"Installed ambientCG CC0 interior PBR maps: {asset_id} ({', '.join(sorted(installed))})")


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
        "Source: https://poly.pizza/m/dcPho4SUA3\n\n"
        "Furniture and working door: Quaternius Ultimate House Interior Pack.\n"
        "License: CC0 1.0 Universal.\n"
        "Source: https://quaternius.com/packs/ultimatehomeinterior.html\n\n"
        "Resident: high-detail Elf Toymaker, rigged GLB with PBR textures and walk/run animations.\n"
        "License: CC0 1.0 Universal.\n"
        "Source: https://grab3d.com/models/characters/elf-toymaker/\n\n"
        "Complete furnished room scene: Mint Medieval Tavern Interior (mesh and embedded textures).\n"
        "License: CC0 1.0 Universal.\n"
        "Source: https://mint.gg/free-3d-models/medieval-tavern-interior\n\n"
        "Interior PBR maps: ambientCG WoodFloor001 and Plaster007.\n"
        "License: CC0 1.0 Universal.\n"
        "Sources: https://ambientcg.com/view?id=WoodFloor001 ; https://ambientcg.com/view?id=Plaster007\n",
        encoding="utf-8",
    )

def main() -> None:
    CACHE.mkdir(parents=True, exist_ok=True)
    install_trees_and_grass_models()
    install_ambientcg_textures()
    install_house()
    install_quaternius_interior_assets()
    install_grab3d_elf_toymaker()
    install_mint_medieval_interior()
    # The complete downloaded GLB already contains its own room textures.
    # Avoid a redundant ambientCG network request: it timed out in Windows CI
    # after all required room assets had already been downloaded and verified.
    write_credits()
    print("KINGDOMS_WORLD_ASSETS_OK")


if __name__ == "__main__":
    main()
