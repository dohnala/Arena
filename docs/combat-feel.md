# Combat feel

This is the playable baseline through Phase 5B.6d and 5B.7f. Use it to decide
what a future change should preserve. See [gameplay and combat](gameplay-and-combat.md)
for implementation details, [multiplayer](multiplayer.md#testing) for test evidence,
and [status and roadmap](status-and-roadmap.md) for approvals.

## What the Warrior can do

Move with WASD while aiming with the mouse. Forward, backward and strafe
animations follow movement relative to facing. When you steer during either
slash or spin, movement is capped at 6 m/s (60% of the normal 10 m/s).
Slash leg cadence follows actual travel. Without steering, the attack takes
its animated step. Each swing keeps its own aim. The next swing can turn.

Tap primary to chain attacks or hold to repeat. At 60 Hz the two slashes
and one of two spinning finishers take 34, 34 and 40 ticks when chained.
Releasing finishes the current swing and honours a deliberately queued tap.
Without a follow-up, the movement cap returns to normal over 150 ms from
the chain point. The tooltip shows the base rate of 1.5/s. The sustained
three-hit sequence takes 1.8 s. Revisit that distinction during HUD work.

| Action | Health damage per target | Poise damage | Commitment |
|---|---|---|---|
| Slash | 2–3 | 10 | Can steer or cancel into an ability |
| Spinning finisher | 3–5 | 30 | Same control as a slash, full circle |
| Blazing Charge | 2–6 | 40 | Up to 8 m straight ahead, 5 s cooldown |
| Ground Slam | 6–9 | 50 | Committed in the air, control returns on landing, 5 s cooldown |
| Roll | None | None | 6.5 m unobstructed in 420 ms, 2 s cooldown |

The server rounds the modified endpoints before rolling damage. Charge
checks each target once at first contact. Its five equal distance bands
start at 120% and increase by 20 percentage points through 200%. A wall or
grounded Ravager stops travel without a slide or refund. Teammates can pass
through each other.

## Input and Roll

One pending action can wait 150 ms. A ready Roll takes priority over Charge,
then Slam, then primary. Primary cannot replace a pending dodge. A deliberate
combo tap has its own 200 ms window. Roll, Charge travel and airborne Slam
remain committed. Buffering an action does not start it early.

Roll prevents damage during the first 150 ms, including both hits if two
enemies connect together. At 60 Hz this covers ticks 1–9 of 26. The server
uses elapsed time even if a wall limits movement. Protection starts when
Roll starts. A dodged hit produces no damage feedback.

**Example.** Finish Slash 2, roll to the other side of a target and attack
within 500 ms after recovery to spin. Roll before Slash 2 finishes its last
damage window and the next attack repeats Slash 2. A miss still earns the
next step once that window closes. The same rule applies to both spins.
The saved step identifies the finisher, so the spin variant can change.

Holding primary or buffering a fresh tap near the end of Roll resumes on
the first free tick. An old queued tap is discarded. With no input there
is no automatic attack. Expiry, Charge, Slam and death clear the saved step.
The dedicated Roll attack is deferred to preserve this simple choice.

## Reading the fight

- Wind-ups show attack areas. A safe first approach can trigger a scream or
  roar. Rushing, close spawns and shared encounter limits suppress repetitive
  introductions. A cancelled attack clears its warning.
- Camera impact, enemy flashes, wounds and material-specific impacts confirm
  contact. Swings, Roll, Charge and Slam also have sound on a miss. Incoming
  damage uses a red edge vignette. Keep pushback, flinch and hit freeze out
  of the baseline as recorded in [decisions](decisions.md#staggers-only).
- Each local player sees one floating number per confirmed outgoing hit.
  Nearby numbers separate, pop, rise slightly and fade. A light-blue
  **Staggered** announcement is shared by viewers for a Ravager break. It
  lasts up to 1.1 s and ends early on death or recovery. Husk breaks stay quiet
  in the text layer. F4 toggles white poise meters and blue stagger tint locally.

| Enemy | Health | Poise | What causes a break | Opening |
|---|---:|---:|---|---|
| Temple Husk | 22 | 30 | Any hit that depletes poise | 0.8 s |
| Ravager | 50 | 140 | Charge or Slam while the Ravager is grounded | 1.5 s |

Uninterrupted regeneration starts after 1.5 s at 15 points/s. A break stops
the current grounded action. Hits still damage health but cannot restart the
reaction. Recovery refills poise and grants 1.5 s of poise immunity.
The Ravager's 1.2 s step-back clip plays at 80% speed. Its body stays in
place. Primary attacks and airborne hits can take it to one point. Jumping
does not reset poise. Try a full combo (50), Charge (40) and Slam (50)
without a regeneration gap. Teammates contribute to the same meter.

## Future options, not implemented

The owner wants to revisit these four ideas. The designs below are suggestions.

| Idea | First experiment | What to check |
|---|---|---|
| Critical hits | Roll once per target on the server. Give the confirmed number a gold accent and a stronger pop. Keep poise damage fixed initially. | Can players distinguish a critical slash from an ordinary high-damage finisher? |
| Execution attacks | Offer a deliberate close-range finisher against a weakened elite. Test a short commitment and a clear eligibility cue. | What happens when a teammate kills the target during startup? Avoid forced camera changes or lost controls. |
| Elemental status effects | Start with one effect such as burning. Put a small duration icon near health and refresh it instead of spawning text on every tick. | Define ownership, stacking and refresh rules before adding interactions. Check readability in groups. |
| Combo indicator | During the final HUD pass, test two small marks on the primary icon and a highlight when the finisher is ready. | Use the same earned step and Roll expiry as gameplay. Clear it on consumption, expiry, ability use or death. |

## Where to resume

Phase 5C is pending approval. Test groups for escape routes, overlapping
warnings, camera motion, audio density, text crowding and repeated co-op
staggers. Leave per-room balancing for progression work. Track moving
Ravager collision corrections and missed enemy snapshots separately in
the multiplayer roadmap.
