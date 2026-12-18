# Decisions and their reasons

Each entry is a settled choice. Entries marked **protected** need the owner's explicit approval to change. Fixing a bug inside
one is fine; replacing the approach isn't.

## Dedicated server with prediction

**Protected.** The owner asked for a client and a dedicated server, built on Godot's own multiplayer API. The server decides
everything and the owner's client predicts its player, so controls feel immediate and clients can't report false hits.
Cost: `simulate()` must stay deterministic and its whole state must fit in the snapshot.

## Replaceable transport and lobby

**Protected.** `NetworkTransport` and `LobbyService` hide ENet and the server's lobby because a Steam release is planned.
Don't call ENet classes outside `multiplayer/transport/`.

## Strict version check

Game and protocol versions must be equal. Changes to network messages are frequent, and a clear refusal is better than
strange behaviour.

## One lobby per server process

Simple, and several processes can host several matches. The empty arena stays loaded after the last player leaves, because
unloading it at once caused a Godot `tree_exiting` error on Linux.

## D3D12 and the Mobile renderer

**Protected.** On 2026-11-27 the project moved to Vulkan and Forward+. The owner's AMD RX 5700 driver then crashed about 20
times, sometimes needing a reboot. On 2026-12-04 it went back to Direct3D 12 and Mobile, and the game ran fine afterwards.
Which of the two was the cause isn't known. Don't add features that need Forward+: screen, depth or normal reads, SSAO,
SSR, SDFGI, volumetric fog.

## Simulation separate from presentation

**Protected.** `PlayerModel` and effects only read state. That lets the server run headless and replays run without
restarting effects.

## Root motion taken from the clips

Rolls, jumps and unsteered primary attacks follow the clip's path, stored as metadata
so the server can compute it without animating. Steering overrides primary travel until
the next swing. Ordinary slashes use directional legs and restore the authored turn
at the spine. Spins retain the full-body animation so the feet turn with the sword.

## Short wind-ups

The build script cuts or speeds up the pull-back of each player attack, so a press answers at once. Enemy wind-ups stay
long on purpose: players need to see them.

## Hits by sector, not by physics

Attacks test a sector on the floor in a time window, not the sword's collision. It is predictable, easy to tune, works on
the server and ignores height, as the owner asked.

## Players pass through small enemies

**Protected.** The owner tried smaller collision shapes first, then turned collision off so that nobody gets stuck in a
pack. Big enemies may block.

## Staggers only

**Protected.** Pushback, flinch and hit freeze were built, tested and removed at the owner's request. Only staggers remain,
with the unstoppable rule as the counterweight. Hits still carry a "knockback" strength, used only to tell heavy from light.

## Trails along baked arcs

The trail first followed the blade, and every jitter of the hand showed. Arcs are now baked once per clip and flattened.
The ember particles replaced a flame texture, which stretched.

## Flat quads instead of decals

Mobile draws at most 8 decals on a mesh and the floor is one mesh that already has some.

## Animation libraries built by scripts

Names, loops, cuts and measured times live in a script, so the result can be rebuilt and reviewed.

## Level assets live with the level

More themes are expected, so the Ancient Temple keeps its own textures, materials and props.

## No GodotGAS

On 2026-12-02 the GodotGAS plugin was evaluated for attributes, buffs and abilities. The advice was against it: it had no
networking or prediction, its abilities wait with `await`, and durations run on real time, so nothing could be rolled
back. The owner answered "Not now" to building an alternative.

When it is time, the **suggested** design is a small system of our own: effects as resources with durations in ticks,
active effects as plain data inside the simulation state, attributes recalculated each tick, abilities that advance tick
by tick, and visual cues on clients only. The design isn't approved.

## Server address outside git

**Protected.** The owner doesn't want the address in the repository. It lives in the ignored `network_local.cfg`.

## Summary: ask before redesigning

1. Server authority, prediction, the snapshot format and the role split in `PlayerNetworking`
2. The transport and lobby interfaces, and the version check
3. The renderer, graphics driver and antialiasing settings
4. `Player.simulate()` and its separation from `PlayerModel`
5. Combo, special and charge rules, and how they feel (timings, speeds, distances)
6. The hit model (`AttackHits`) and targeting (`AttackTargeting`)
7. Husk staggers and the unstoppable rule
8. Camera angle, follow behaviour and dead zones
9. The animation and Tripo pipelines, including the humanoid retargeting
10. The look of finished effects and the HUD
11. The hosting setup and release process
12. Folder structure
