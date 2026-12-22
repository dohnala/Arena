# Arena Roadmap 1.0

**Active topic** — None selected. The order below is for navigation. Pick one topic at a time.

| Topic | Status | What remains |
|---|---|---|
| [Characters](#characters) | Planned | Male and female options, bow, axe and magic characters |
| [Enemies](#enemies) | Planned | More types, attack variants, packs and elites |
| [Upgrades](#upgrades) | Planned | Character-specific and shared upgrades |
| [Currencies and shops](#currencies-and-shops) | Planned | Run currency, shops, permanent progression and a cosmetics decision |
| [HUD and UI](#hud-and-ui) | Planned | HUD polish, options and settings |
| [Music and audio](#music-and-audio) | Planned | Ambience, music and dialogue |
| [Complete map](#complete-map) | Planned | Concept art and 10–20 connected, populated rooms |
| [Training](#training) | Planned | Practice with a chosen character, progression and enemy setup |
| [Combat feel](#combat-feel) | Baseline implemented | Roll review and group testing pending approval |

## How to track a topic

1. Select a topic, name it above and change its status to **Analysis**.
2. Review what exists, agree on scope and define how to tell when it works.
3. Add numbered phases under the topic or link a detailed plan. Mark it **In progress** when work starts.
4. Check off each verified result. Record review notes and deferred work in the linked plan or [development log](status-and-roadmap.md).
5. Once the agreed scope passes review, mark the row **Done** and clear the active topic.

New ideas go under the relevant heading. Label optional ideas separately so they don't block completion.

## Characters

The male Warrior is the only playable character.

- [ ] Support male and female characters.
- [ ] Add a bow wielder.
- [ ] Add an axe wielder.
- [ ] Add a magic user.

## Enemies

The Ancient Temple currently has a Temple Husk (zombie) and a Ravager (mutant).

- [ ] Expand the enemy roster with new types, including casters.
- [ ] Create variants of existing enemies with distinct attack sets.
- [ ] Allow enemies to appear in packs.
- [ ] Add elites with special abilities such as shields or area attacks.

## Upgrades

- [ ] Design and implement character-specific upgrades that let abilities work together in new ways.
- [ ] Design and implement shared upgrades that any character can use.
- [ ] For each upgrade, define its gameplay effects and update visuals, sounds and UI where needed.

## Currencies and shops

- [ ] Add a currency that resets at the start of each run.
- [ ] Place shops in selected rooms where players can spend run currency on upgrades, weapons and healing.
- [ ] Add a currency that carries over between runs and buys lasting improvements to abilities, stats or health.

**Optional idea** — A separate currency could unlock skins and other cosmetics.

## HUD and UI

The current HUD shows health, abilities, cooldowns and tooltips.

- [ ] Polish the HUD, including the fit of four abilities on the three-slot backplate.
- [ ] Review the combo indicator and clarify the difference between Cinder Slash's attack rate and full combo timing.
- [ ] Build and polish the options and settings windows.

## Music and audio

The Warrior, Temple Husk and Ravager already have combat sounds and vocal reactions.

- [ ] Add ambient sounds to the rooms.
- [ ] Add background music.
- [ ] Add character dialogue.

## Complete map

The Ancient Temple is currently one playable room.

- [ ] Create concept images for the full map and its room layouts.
- [ ] Generate a first set of 10–20 distinct rooms.
- [ ] Connect rooms so players can choose paths through a run toward a boss.
- [ ] Populate rooms with enemies, props and opportunities to improve the character.

## Training

- [ ] Add a Training option to the menu.
- [ ] Let players choose a character and set their starting progression for the session.
- [ ] Let players choose enemy types, how many of each to face and the difficulty.
- [ ] Start the session in a training room with the selected character, progression and enemies.

## Combat feel

See [Combat feel](combat-feel.md) for the playable baseline through phases 5B.6d and 5B.7f,
including Roll examples, tuning values and future ideas.

- [x] Add directional movement, steering during attacks and aim control between swings.
- [x] Support tap and hold combos, buffered actions and ability cancels.
- [x] Tune combo timing, damage, Charge distance scaling, obstacle stops and Ground Slam recovery.
- [x] Give Roll a brief damage protection window and preserve earned combo steps after recovery.
- [x] Show enemy attack areas and timing, confirmed damage numbers and stagger feedback.
- [x] Add camera impacts, enemy flashes, wounds, sword trails, damage vignette and combat audio.
- [x] Implement shared enemy poise and distinct stagger rules for the Husk and Ravager.
- [ ] Review the completed Phase 5B.6d Roll validation and Temple Husk slash impact sounds.
- [ ] Once approved, run Phase 5C group tests for escape routes, overlapping warnings, camera motion, audio, text readability and repeated co-op staggers.
