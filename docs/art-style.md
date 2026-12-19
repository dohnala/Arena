# Art style

## Direction

Stylised, hand-painted and slightly cartoonish, not realistic. *Hades* is the reference for camera, readability and mood.
Characters have dark painted outlines in their textures. The world is an old, worn temple: dark, with warm fire against
cool violet-tinted moonlight.

References in the repository: `levels/ancient_temple/concept_art/ancient_temple.png`, `characters/concept_art/`.

## Rules

| Topic | Rule |
|---|---|
| Readability | From the fixed far camera: clear shapes, little fine noise, nothing that hides players or enemy attacks |
| Detail | Comes from painted albedo. The owner removed normal maps from walls and floor and called them useless for this style |
| Stone | Props must match the wall and floor stones in colour and scale |
| Scale | 1 unit = 1 m. Floor tiles follow the 1 m grid; build walls and floors in whole stones |
| Characters | The warrior's collision capsule is 2.75 m tall; the husk is 2.6 m |
| Ravager | Aim for 1.5 times the Warrior's idle mesh height, about 3.7 m including dorsal spikes |
| Background | Plain near-black. Painted backdrops were removed |
| Fog | Volumetric fog is off by the owner's choice and doesn't work in the Mobile renderer anyway |

## Camera

Orbit angle 60°, pitch -50°, field of view 25°, following the player with a small dead zone that widens during attacks.
Earlier settings caused health bars to jitter and the camera to jump with attacks, so treat these numbers as tuned.

## Colour language

| Meaning | Look |
|---|---|
| Player attacks, fire | Yellow core, orange, red, then dark smoke |
| Warrior Ground Slam | Orange cracks over a black scorch |
| Ravager landing | Short, thick near-black fractures with tapered branches and no glow, dark plum chips sampled from the Ravager's armour and short dust puffs |
| Undead wounds | Dark, nearly black-green ichor with little shine |
| Warrior wounds | Short spray of dark red drops with a thick black rim. Fewer drops than a sword strike, no floor stains |
| Undead death | Black ash, **not** grey, green or glowing |
| Spawning | Burning orange rune circle |
| Players | Soft colours at the feet (`PlayerColors`) as a thin rim like the enemy telegraphs' (no fill, 0.65 opacity, `player_ring.gdshader`), shown only with two or more players in the arena; bodies unchanged |
| HUD | Slate, gold frames, red drapes, parchment text |
| Cooldowns | Grey icon with a number, no sweep or bar |

## Owner's taste, learned from feedback

Liked:

- Effects that start at the right moment, such as the charge flame only once the sword points forward.
- Subtle dust, small sharp particles, variation in size and colour.
- Trails with even, circular curves.

Rejected, so don't bring them back unasked:

- Pushback, flinch and hit freeze.
- The ink-outline post-process.
- Smoothing and antialiasing that blur the picture.
- Large blurry particles, and textures stretched along a trail.
- The splatter version of the ichor, and the flare and floor cracks on spawning.

## Performance

The renderer is Mobile and the owner's graphics card has been unstable with other settings. Prefer flat quads, few lights
with shadows, and particles that end quickly. Offer expensive ideas with their cost before building them.
