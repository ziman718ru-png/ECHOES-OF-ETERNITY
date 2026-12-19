#!/usr/bin/env python3
"""Download a small, license-safe set of Poly Haven CC0 glTF models for ECHOES OF ETERNITY."""
import hashlib
import json
import os
import re
import sys
import subprocess
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Assets" / "PolyHaven"
UA = "ECHOESOfEternity/0.2 (https://github.com/ziman718ru-png/ECHOES-OF-ETERNITY; Android game assets)"
API = "https://api.polyhaven.com"

def get_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=45) as response:
        return json.load(response)

def safe_name(url, fallback):
    name = Path(urllib.parse.urlparse(url).path).name
    return re.sub(r"[^A-Za-z0-9._-]", "_", name or fallback)

def download(url, dest, expected_md5=None):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    dest.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(req, timeout=90) as response, dest.open("wb") as out:
        while True:
            chunk = response.read(1024 * 1024)
            if not chunk:
                break
            out.write(chunk)
    if expected_md5:
        digest = hashlib.md5(dest.read_bytes()).hexdigest()
        if digest.lower() != expected_md5.lower():
            dest.unlink(missing_ok=True)
            raise RuntimeError(f"MD5 mismatch for {dest.name}")

def download_medieval_road():
    """Fetch a small CC0 low-poly medieval dirt-path tile for the forest trail."""
    url = "https://cdn.3dassets.dev/assets/28729/v1/model.glb"
    dest = ROOT / "Assets" / "World" / "MedievalDirtPathTile.glb"
    download(url, dest)
    data = dest.read_bytes()
    if len(data) < 5000 or data[:4] != b"glTF":
        dest.unlink(missing_ok=True)
        raise RuntimeError("The medieval dirt-path GLB failed its integrity check.")
    # Godot 4.4 does not import KHR_mesh_quantization. Dequantize the model.
    converted = dest.with_name("MedievalDirtPathTile_godot.glb")
    subprocess.run(["npx", "--yes", "@gltf-transform/cli", "dequantize", str(dest), str(converted)], check=True, cwd=ROOT)
    converted.replace(dest)
    data = dest.read_bytes()
    json_length = int.from_bytes(data[12:16], "little")
    glb_json = data[20:20 + json_length].decode("utf-8")
    if "KHR_mesh_quantization" in glb_json:
        raise RuntimeError("The dirt-path model still requires KHR_mesh_quantization.")
    (dest.parent / "LICENSE.txt").write_text(
        "Medieval MMO Starter Realm - Dirt Path Tile\n"
        "Source: https://3dassets.dev/assets/medieval-mmo-starter-realm-dirt-path-tile-aec68d8f\n"
        "Model: https://cdn.3dassets.dev/assets/28729/v1/model.glb\n"
        "License: CC0 1.0 Universal\n",
        encoding="utf-8"
    )
    print("Downloaded CC0 medieval dirt-path tile:", len(data), "bytes")

def main():
    assets = get_json(API + "/assets?type=models")
    wanted = [
        ("tree", ("fir", "pine", "spruce", "oak", "jacaranda", "tree"), ("trees",)),
        ("rock", ("boulder", "rock", "stone", "cliff"), ("rocks", "stone", "boulders")),
        ("plant", ("fern", "shrub", "grass", "plant", "foliage"), ("plants", "foliage", "ground cover")),
    ]
    chosen = []
    for role, keywords, category_terms in wanted:
        candidates = []
        for asset_id, meta in assets.items():
            name_text = " ".join([asset_id, meta.get("name", "")]).lower()
            category = str(meta.get("category", "")).lower()
            normalized_category = category.replace("&", " ").replace("/", " ")
            # Require a matching Nature category as well as a matching asset name.
            # This prevents e.g. "Rockingchair" from being selected as a rock.
            in_category = any(term in normalized_category for term in category_terms)
            name_tokens = set(re.findall(r"[a-z0-9]+", name_text))
            has_keyword = any(word in name_tokens for word in keywords)
            if in_category and has_keyword:
                candidates.append((asset_id, meta))
        # Prefer recognizable outdoor species and avoid dead trunks / indoor props.
        def score(item):
            asset_id, meta = item
            text = (asset_id + " " + meta.get("name", "")).lower()
            if role == "tree":
                return (0 if any(w in text for w in ("fir", "pine", "spruce", "oak", "jacaranda")) else 1, asset_id)
            if role == "rock":
                return (0 if any(w in text for w in ("boulder", "rock", "stone", "cliff")) else 1, asset_id)
            return (0 if any(w in text for w in ("fern", "shrub", "grass")) else 1, asset_id)
        candidates.sort(key=score)
        if candidates:
            chosen.append((role, candidates[0][0], candidates[0][1]))
    if len(chosen) < 2:
        raise RuntimeError("Poly Haven API did not return enough tree/rock models.")

    manifest = {"provider": "Poly Haven", "license": "CC0 1.0", "source": "https://polyhaven.com", "assets": []}
    for role, asset_id, meta in chosen:
        files = get_json(API + "/files/" + urllib.parse.quote(asset_id))
        variants = files.get("gltf") or files.get("glb") or {}
        one_k = variants.get("1k") or variants.get("2k") or next(iter(variants.values()), {})
        model = one_k.get("gltf") or one_k.get("glb")
        if not model or not model.get("url"):
            print(f"Skipping {asset_id}: no glTF download available", file=sys.stderr)
            continue
        folder = OUT / asset_id
        main_name = safe_name(model["url"], asset_id + ".gltf")
        download(model["url"], folder / main_name, model.get("md5"))
        included = model.get("include", {})
        for rel_name, info in included.items():
            if not info.get("url"):
                continue
            rel = Path(rel_name)
            if rel.is_absolute() or ".." in rel.parts:
                raise RuntimeError("Unsafe dependency path from asset provider")
            download(info["url"], folder / rel, info.get("md5"))
        manifest["assets"].append({
            "role": role, "id": asset_id, "name": meta.get("name", asset_id),
            "model": "res://Assets/PolyHaven/" + asset_id + "/" + main_name,
            "license": "CC0 1.0", "source": "https://polyhaven.com/a/" + asset_id
        })
        print(f"Downloaded {role}: {asset_id} ({main_name})")
    if len(manifest["assets"]) < 2:
        raise RuntimeError("Fewer than two usable glTF models downloaded.")
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "asset_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    (OUT / "CREDITS.txt").write_text(
        "3D models downloaded from Poly Haven. Assets are CC0 1.0.\n"
        "https://polyhaven.com/\n"
        "The Poly Haven API requires a unique User-Agent and visible attribution when using the live API.\n",
        encoding="utf-8"
    )
    download_medieval_road()

if __name__ == "__main__":
    main()
