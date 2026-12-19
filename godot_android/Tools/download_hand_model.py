#!/usr/bin/env python3
"""Download a compact CC0 rigged anatomical right hand for the first-person view model."""
from __future__ import annotations
import hashlib
import json
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Assets" / "Hands"
TARGET = OUT / "PosableRightHand.glb"
USER_AGENT = "ECHOESOfEternity/1.0 (CC0 asset integration; Godot 4.4.1)"

SOURCES = [
    (
        "https://www.innerscene.com/api/library/posable-anatomical-right-hand-f6098b4f/download",
        "Innerscene — Posable anatomical right hand",
        "https://www.innerscene.com/tools/library/3d-parts/posable-anatomical-right-hand-f6098b4f",
    ),
    (
        "https://willitblender.dev/api/public/download/1fda09d0-bcdd-4696-a555-aff3022443ea",
        "WillItBlender — 3D Human Hand Model",
        "https://willitblender.dev/assets/1fda09d0-bcdd-4696-a555-aff3022443ea",
    ),
]

def fetch(url: str, dest: Path) -> None:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=90) as response, dest.open("wb") as target:
        while True:
            block = response.read(1024 * 512)
            if not block:
                break
            target.write(block)

def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    errors: list[str] = []
    chosen = None
    temp = TARGET.with_suffix(".download")
    try:
        for url, name, page in SOURCES:
            try:
                fetch(url, temp)
                data = temp.read_bytes()
                if len(data) < 20 or data[:4] != b"glTF":
                    raise RuntimeError(f"response was not a GLB file ({len(data)} bytes)")
                declared_size = int.from_bytes(data[8:12], "little")
                if declared_size > len(data) or declared_size < 20:
                    raise RuntimeError("GLB header size is invalid")
                temp.replace(TARGET)
                chosen = {"name": name, "source": page, "license": "CC0 1.0", "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
                print(f"HAND_MODEL_DOWNLOADED {name} bytes={len(data)} sha256={chosen['sha256']}")
                break
            except Exception as exc:
                errors.append(f"{page}: {exc}")
                temp.unlink(missing_ok=True)
        if chosen is None:
            raise RuntimeError("Could not retrieve a valid CC0 hand model. " + " | ".join(errors))
        (OUT / "hand_manifest.json").write_text(json.dumps(chosen, indent=2, ensure_ascii=False), encoding="utf-8")
        (OUT / "CREDITS.txt").write_text(
            f"{chosen['name']}\nSource: {chosen['source']}\nLicense: CC0 1.0\n"
            "Model is used as a first-person hand view model.\n",
            encoding="utf-8",
        )
    finally:
        temp.unlink(missing_ok=True)

if __name__ == "__main__":
    main()
