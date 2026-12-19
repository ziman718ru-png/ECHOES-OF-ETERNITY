#!/usr/bin/env bash
set -euo pipefail

IMAGE="barichello/godot-ci:4.4.1@sha256:274a9a1849ec64d0ce8577ccf698bd1b97f9994c150a8e9783e561533e568708"
OUT="$GITHUB_WORKSPACE/build-output"
mkdir -p "$OUT"

docker pull "$IMAGE"
docker run --rm \
  -v "$GITHUB_WORKSPACE:/workspace" \
  -w /workspace/godot_android \
  "$IMAGE" bash -lc '
    set -euo pipefail
    GODOT="$(command -v godot)"
    test "$("$GODOT" --version)" = "4.4.1.stable.official.49a5bc7b6"

    test -s Assets/StylizedTrees/tree_manifest.json
    test -s Assets/Hands/PosableRightHand.glb
    test -s Assets/Hands/hand_manifest.json
    test -s Assets/PolyHaven/asset_manifest.json
    test -s Assets/World/MedievalDirtPathTile.glb

    mkdir -p build/windows
    "$GODOT" --headless --editor --path . --quit 2>&1 | tee build/windows/import.log
    if grep -E "SCRIPT ERROR:|Parse Error:|Failed to load script" build/windows/import.log; then
      echo "::error::GDScript parse or load failure."
      exit 1
    fi

    echo "Checking the fully textured 3D environment..."
    "$GODOT" --headless --path . --quit-after 900 -- --smoke-world 2>&1 | tee build/windows/world.log
    grep -F "STYLIZED_ASSETS_READY" build/windows/world.log
    grep -F "WORLD_SMOKE_TEST_OK" build/windows/world.log

    echo "Checking PC controls, imported hand, journal and automatic rewards..."
    "$GODOT" --headless --path . --quit-after 1200 -- --force-pc --smoke-pc 2>&1 | tee build/windows/pc-features.log
    grep -F "WINDOWS_PC_FEATURES_SMOKE_TEST_OK" build/windows/pc-features.log
    grep -F "QUEST_REWARD_AUTO_GRANT_OK" build/windows/pc-features.log
    grep -F "CC0_HAND_MODEL_READY" build/windows/pc-features.log

    echo "Checking quest and combat..."
    "$GODOT" --headless --path . --quit-after 900 -- --force-pc --smoke-quest 2>&1 | tee build/windows/quest.log
    grep -F "FIRST_QUEST_SMOKE_TEST_OK" build/windows/quest.log

    echo "Exporting complete Windows executable..."
    "$GODOT" --headless --path . --export-release "Windows Desktop" "build/windows/ECHOES OF ETERNITY.exe" 2>&1 | tee build/windows/export.log
    test -s "build/windows/ECHOES OF ETERNITY.exe"

    echo "Exporting companion content pack..."
    "$GODOT" --headless --path . --export-pack "Android Content" "build/windows/ECHOES_CONTENT.pck" 2>&1 | tee build/windows/content-pack.log
    test -s "build/windows/ECHOES_CONTENT.pck"

    printf "%s\n" \
      "ECHOES OF ETERNITY — Windows PC" \
      "" \
      "Run ECHOES OF ETERNITY.exe and keep ECHOES_CONTENT.pck beside it." \
      "" \
      "WASD: move | Mouse: look | Hold CTRL: release cursor / release CTRL: recapture" \
      "Left mouse or F: attack | SPACE: dash | P: pause | F1: settings | ESC: toggle cursor" \
      "" \
      "Independent animation options: trees, leaves and bushes, grass." \
      > build/windows/README.txt

    printf "%s\n" \
      "Quaternius — Stylized Nature MegaKit, CC0 1.0." \
      "https://quaternius.com/packs/stylizednaturemegakit.html" \
      "" \
      "Poly Haven — selected nature models, CC0 1.0." \
      "https://polyhaven.com/license" \
      "" \
      "3DAssets.dev — Medieval MMO Dirt Path Tile, CC0 1.0." \
      "https://3dassets.dev/assets/medieval-mmo-starter-realm-dirt-path-tile-aec68d8f" \
      "" \
      "Innerscene — Posable anatomical right hand, CC0 1.0." \
      "https://www.innerscene.com/tools/library/3d-parts/posable-anatomical-right-hand-f6098b4f" \
      > build/windows/ASSET_CREDITS.txt

    ls -lh build/windows/*
    sha256sum "build/windows/ECHOES OF ETERNITY.exe" build/windows/ECHOES_CONTENT.pck
  '

cd "$GITHUB_WORKSPACE/godot_android/build/windows"
zip -9 "$OUT/ECHOES-OF-ETERNITY-Windows.zip" \
  "ECHOES OF ETERNITY.exe" "ECHOES_CONTENT.pck" README.txt ASSET_CREDITS.txt
test -s "$OUT/ECHOES-OF-ETERNITY-Windows.zip"
ls -lh "$OUT/ECHOES-OF-ETERNITY-Windows.zip"
sha256sum "$OUT/ECHOES-OF-ETERNITY-Windows.zip"
