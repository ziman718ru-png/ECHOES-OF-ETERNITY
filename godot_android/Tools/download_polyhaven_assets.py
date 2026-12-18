#!/usr/bin/env python3
"""Download a small, license-safe set of Poly Haven CC0 glTF models for ECHOES OF ETERNITY."""
import hashlib
import json
import os
import re
import sys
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

def main():
    assets = get_json(API + "/assets?type=models")
    wanted = [
        ("tree", ("tree", "pine", "spruce", "fir", "oak")),
        ("rock", ("rock", "boulder", "stone")),
        ("plant", ("fern", "bush", "grass", "plant")),
    ]
    chosen = []
    for role, keywords in wanted:
        candidates = []
        for asset_id, meta in assets.items():
            text = " ".join([asset_id, meta.get("name", ""), meta.get("category", ""), " ".join(meta.get("tags", []))]).lower()
            if any(word in text for word in keywords):
                candidates.append((asset_id, meta))
        # Prefer natural outdoor items and avoid very specific indoor props.
        candidates.sort(key=lambda item: (0 if any(w in (item[0] + " " + item[1].get("category", "")).lower() for w in keywords[:2]) else 1, item[0]))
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

if __name__ == "__main__":
    main()
