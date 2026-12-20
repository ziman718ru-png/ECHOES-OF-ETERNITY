# Runic Armored Hand Preview

A lightweight procedural first-person casting gauntlet used by ECHOES OF ETERNITY.

- `Scenes/ArmoredHandPreview.tscn` is a standalone visual preview.
- `Scripts/armored_hand_preview.gd` builds the detailed cosmetic gauntlet with procedural PBR surface variation and batched meshes.
- The gameplay scene reuses the same model with `preview_mode=false`, so no extra preview camera or lights are created in-game.
- Palm orbit runes and spell-pulse effects are cosmetic; gameplay rules and damage logic are unchanged.

Open `Scenes/ArmoredHandPreview.tscn` in Godot to inspect the model.
