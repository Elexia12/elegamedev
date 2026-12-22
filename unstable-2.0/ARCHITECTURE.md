# Architecture

## The host simulates everything, crew included
Clients send input (`Crew._send_input`) and draw smoothed poses. Two people pulling one crate, or dragging each other,
only works if one machine solves it. **The cost: clients feel their ping in their own movement.** Looking around is local.
`Mission` sends poses 30 times a second (unreliable), state on change (reliable), and one-shot sounds.

## Crew (`scripts/crew/crew.gd`)
Ten rigid bodies on joints, 74–84 kg. A hover spring under the torso stands in for legs; the limbs are driven to poses by
springs scaled by `muscle`, which drops to 0 when limp and recovers gradually. A hand is a spring of limited force between
the grip point and where you're looking, with its reaction on your torso. `crew_looks.gd` is only looks.

## Items (`scripts/items/`)
`Prop` is the base: mass, value, damage, buoyancy, replication. Jack, wrench, blaster, winch, hook and cart extend it.
- Carts are pushed below the bar, or every bump would flip them, and the tray grips its load (`Cart._hold_load`),
  because the cart's own body has to be slippery.
- Big props get a wide two-handed grip, so they can be steered.

## Station (`scripts/station/`)
- `Station.instability` runs 0 to 1. Stages set the lean; "lean" means that gravity tilts inside the `inside` area.
- `PressureMain` shares pressure between the open valves. `Flood` volumes rise with instability and can be drained.
- `Deck` planks carry a limited load for a limited time. `Truck` counts what is physically in the bed.

## Art
`shaders/toon.gdshader` (light bands, painted patches), `outline` (inverted hull), `noodle` (arms), `water`. No textures
or imported models: `tools/build_scenes.gd` made every mesh and scene (see the overwrite warning in `CLAUDE.md`).

## Traps already hit
- `Vector3.slerp` breaks on nearly parallel vectors. Blend "up" with `lerp(...).normalized()`.
- Seams between floors: a 5 cm gap or lip stops a loaded cart dead.
