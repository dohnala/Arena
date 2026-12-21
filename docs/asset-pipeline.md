# Asset pipeline

## Overview

```
concept image → Tripo (model, texture, rig) → clean-up → Godot import
Mixamo clips  → Godot retargeting → build script → animation library
ChatGPT image → processing → shader or HUD texture
```

The owner makes concept art and effect textures with ChatGPT and approves the results. If you need an image, write the
prompt; [`assets/vfx/spawn_rune_prompt.md`](../assets/vfx/spawn_rune_prompt.md) is a good example.

**Ask before downloading anything or spending Tripo credits beyond what was asked for.**

## Tripo MCP

The `tripo` MCP server (`https://msapi.tripo3d.ai/mcp`) works with the owner's own Tripo Studio account and signs in with
OAuth. It is configured per user, not in this repository, so each agent needs its own setup. Claude Code also uses the
`tripo-studio-mcp` skill.

Rules:

- Use one stable `idempotency_key` per job. If a submission's result is unclear, look up that key; don't submit again.
- Poll the task until it finishes before using its result.
- Upload with an upload grant and an HTTP PUT. Never log grants, signed links or keys.
- `tripo_get_model_asset` doesn't return a model file. Download through `tripo_export_model`, then `tripo_get_model_export`.

### Characters and enemies

Settings used for the warrior and the husk:

1. **Concept sheet:** front, side and back in a T-pose, saved in `characters/concept_art/`.
2. **Split it into views.** Tripo's "left" view faces image-left. A side view facing image-right is therefore "right".
3. **`tripo_multiview_to_model`:** HD v3.1, 30,000 triangles, 2K PBR texture.
4. **Optional clean UVs:** `tripo_uv_unwrap`. It **drops the colour texture**, so run `tripo_texture_model` afterwards with `delight=false` and `texture_alignment=original_image`. With `delight=true` the husk came out grey and flat.
5. **`tripo_rig_model`:** biped, `mixamo` bone names.
6. **`tripo_export_model`:** FBX with embedded textures.

Getting it into Godot:

1. Godot can't read Tripo's GLBs (`EXT_meshopt_compression`, `KHR_mesh_quantization`). Use the FBX, with `fbx/importer=0` (ufbx) in its import settings.
2. Tripo's rig faces +X and Godot's retargeting expects +Z. Load the FBX with `FBXDocument`, rotate `Armature` by -90° around Y, save it as GLB with `GLTFDocument`. Tripo's `export_orientation=+z` lays the model on its back, so don't use it.
3. Import the GLB with `mixamo_bone_map.tres` and `fix_silhouette`.
4. The model is normalised to 1 m. Both characters use scale 2.75 and are turned by 180° to face -Z.
5. For a player body, re-measure the stride.

No script for steps 1–2 is in the repository: they were done with throwaway scripts.

| Model | Tripo model id |
|---|---|
| Warrior, unrigged | `01a23324-1eef-7f08-92e1-e1b8482adb6f` |
| Warrior, rigged | `01a23325-6403-7796-b6a8-094e2f8cc517` |
| Husk, unrigged | `01a24c96-ddce-79b1-8971-76f8bb9025b9` |
| Husk, rigged | `01a24c9a-6b9d-70a2-8ac6-bbde0ad44c30` |
| Ravager, unrigged | `01a28416-d021-76bb-8a6f-dcc0cf1c097c` |
| Ravager, rigged | `01a28421-cd09-7a15-8fcd-d2e9dbecb083` |

Ravager uses the Mixamo biped rig and the shared humanoid bone map. Its GLB embeds the approved
dark albedo with the bright fissures preserved. A fresh Tripo export contains the lighter original.
Keep `enemies/ravager/model/ravager_dark.png` when reconverting. Ravager uses Body scale 6.0
for about 1.5 times the Warrior's visible idle height. The source mesh is normalized by arm span.

`temple_husk_0.png` was colour-graded by hand (greener). The GLB still contains the ungraded version. Don't replace the PNG
by extracting it again.

### Props

1. Make a concept image that matches the level's stones and tiles; save it in the level's `concept_art/`.
2. Generate the model with fewer triangles than a character.
3. Download the GLB, then set the source, name and height in `tools/prop_import/import_tripo_prop.gd` and run it from the script editor (File > Run). It needs Bun to decode the GLB.
4. The result is a `StaticBody3D` with mesh, material, texture, box collision and the origin on the floor. Check the collision box: obstacles once came out rotated.
5. `StoneColourMatch` can shift a prop's stone towards the wall texture.
6. Place it, then bake the navigation mesh again.

## Animation

All humanoids are retargeted to Godot's humanoid skeleton (`%GeneralSkeleton`), so clips are interchangeable.

| Library | Source | Used for |
|---|---|---|
| `characters/animations/sword_and_shield.res` | 17 Mixamo sources plus `attack_charge` authored in code | Warrior |
| `enemies/temple_husk/temple_husk_animations.res` | Mixamo zombie clips | Husk |
| `enemies/ravager/ravager_animations.res` | Mixamo mutant clips and a custom stagger | Ravager |
| `addons/Animation Library[Standard]` | Quaternius, CC0, 46 clips | The sword grip pose |

The Warrior keeps four idles, four directional runs, roll, two slashes, two spin finishers,
Ground Slam, charge, two deaths and Reaction_Hit_Small. The four primary attack inputs in the animation tree supply
the indices used in multiplayer. Keep their order when changing the library.

The sword build measures `stride_m` for each run from low toe samples on the scaled Warrior.
Rebuild after changing his scale or proportions. The three in-place sources have no useful
root travel. The preview synchronizes the four cycles on a one-second timeline and blends
adjacent directions by the number of cycles needed along each axis.
Name attack sources by kind and variant, e.g. `Attack_Spin_Low.fbx`.
`Attack_Slash_Right_To_Left` opens the combo and `Attack_Slash_Left_To_Right`
is the backhand. The builder maps these to the existing gameplay clip names.
Previously removed source clips can be recovered from
Git at `809f855` with their matching `.import` files.

Adding a Mixamo clip:

1. The owner downloads it: FBX, without skin, in place if offered.
2. Put it in the `mixamo/` folder and copy a neighbour's import settings: imported as an AnimationLibrary, with the bone map, `fix_silhouette` and `fbx/importer=0`. The zombie clips need `mixamo_bone_map_rig5.tres`, except `Die_Forward` and `Die_Backward`, which came off a plain `mixamorig` rig and use `characters/animations/mixamo_bone_map.tres`. Check a new clip's rig name in the FBX before picking the map.
3. Add it to the build script's table (`build_sword_library.gd` or `build_husk_library.gd`) and run that script.
4. Enter measured values in the script, not in the `.res`: wind-up cuts, hit times, strike ends, speeds.

The game uses the built Ravager library. The tracked `Roar.fbx` imports as
an AnimationLibrary using the same settings as `Die.fbx`.
The nine local mutant FBXs in `enemies/animations/mixamo/mutant/` use the standard
`characters/animations/mixamo_bone_map.tres`. After import, run
`GODOT --headless --path . --script res://enemies/ravager/tools/build_ravager_library.gd`.
Keep the full clips. The builder removes horizontal jump travel and subtracts the turn pivot
from hip rotation and position. The server drives these motions and uses the measured hip apex
for descent timing. Run is in place with speed measured from both planted toes.

The same builder calls `enemies/ravager/tools/bake_stagger.gd` for the tenth
clip, `ravager/stagger`. It starts and ends at the first idle pose, with
one right-foot catch step, a low brace and recovery over 1.2 s. The builder
solves both legs at 60 Hz on the 6× rig. No runtime IK or body travel.
Edit the pose curves in the baker and rebuild the library to revise it.

Preview clips in `characters/animations/animation_preview.tscn`. Commands are in [godot-and-ziva.md](godot-and-ziva.md#tools).

**Repository policy.** The owner approves tracking and pushing raw Mixamo FBXs
and their Godot import settings with Arena. See [AGENTS.md](../AGENTS.md)
and the [licensing note](status-and-roadmap.md#technical-debt-and-risks).

## 2D images and effects

- Effect textures: `assets/vfx/`, originals in `assets/vfx/source/`. HUD: `assets/ui/hud/`, originals in its `source/`.
- Masks are white on black and coloured in the shader. Check generated images for real transparency, glow at the edges and crops.
- `effects/tools/make_ichor_splats.gd` generates the ichor stains.
- `tools/floor_grime/` and `tools/texture_wear/` generate the floor's dirt, worn ornament and gold border.
- HUD font: Alegreya Sans SC ExtraBold (SIL Open Font License).
