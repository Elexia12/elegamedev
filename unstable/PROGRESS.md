# UNSTABLE — progress

_Last updated 2026-10-27 (see `git log` on `main` for the latest change)._

**Pick up here (next session):** a hard hit should also knock you off the trolley handle (the owner asked, 2026-10-27).
Work on a branch, then fast-forward `main`.
- Where: `CrewMember._lose_grip()` (`scripts/player/crew_member.gd`, host side, called from `knock()` when the hit's
  momentum ≥ `lose_grip_momentum`). It already drops grab and tool holds and releases machines. Add: remove this crew
  member from any trolley they push. Pushers are a host-side list of peer ids, `Trolley.pushers`
  (`scripts/facility/trolley.gd`; replicated in `net_get`). `Trolley.use()` toggles your id in or out, and
  `_push()` drops knocked-out pushers the same way. Find the trolley with `CrewMember.pushing()` (group "pushables").
  Probably add a small host method on `Trolley` (e.g. `release_pusher(crew)`) rather than calling `use()`, which toggles.
- Watch: while pushing, `CrewMember._tether_to()` holds you behind the handle and cancels sideways velocity. Once you're
  off the list the shove should apply normally on your machine. Check the knock still moves you.
- Test: add to the "Debris: a hard hit knocks things out of your hands" section of `tests/blackwater_test.gd`. Take the
  handle (`_req("use", "PumpHall/Trolley")`, as in the tunnel section), then `_drop_rubble(p.global_position +
  Vector3.UP * 2.07, 7.0)`, check `p.pushing() == null`, then `_stow_rubble()`. A light hit (speed 3.2) should keep you
  on it. Helpers `_drop_rubble` / `_stow_rubble` are at the bottom of the test. `_drop_rubble` presets the rubble's
  velocity history, because a teleported prop otherwise registers a fake impact and its real hit is lost to the cooldown.
- Then run all four tests (CLAUDE.md), update README (the "Debris" bullet in "How the run works", and the Tests list),
  ARCHITECTURE (the `lose_grip_momentum` bullet), this file and the check count in CLAUDE.md.
- After that, the owner plays the debris rules and says how they feel ("Next steps" 1).

Done 2026-10-27, the owner's debris rules:
- **A hard hit makes you let go.** Rubble (any prop) hitting a crew member with 300 kg·m/s or more
  (`CrewMember.lose_grip_momentum`: 60 kg falling from more than ~1.3 m; a thrown crate is ~200) drops what they carry,
  knocks the wrench off the bolt (the bolt keeps its progress) and takes them off the hoist controls. A lighter knock
  still only shoves and stuns. A dazed player's wrench doesn't pick the next bolt back up while LMB stays held.
- **Debris crushes loose salvage.** `Prop.take_hit`: a "debris" prop striking salvage costs condition from its closing
  speed (scaled down when the debris is lighter). Before this, rubble on a 3 kg sensor cost ~2% (the sensor's own jolt
  is small); now ~26%. Owner's call: **bolted salvage takes no debris damage**, but water still damages it.
- Not yet: a hard hit doesn't knock you off the trolley handle. The owner wants it: "Pick up here".

Earlier (2026-10-26), from the owner's playtest: the motor's and sensors' bolts sit on their surfaces like the VFD's;
throwing while looking down no longer flings you after the item; no countdown on screen. The owner checked in play:
sweeping onto the next bolt with LMB held works, and the sensors' small bolts are easy enough to hit. Later: a per-bolt
unscrew animation in `Bolt` (keep it visual, no loose physics bolts).

## Where things stand
Two playable greybox missions (the main menu's Mission picker; details in `README.md`):
- **Blackwater Station** (default, "prototype 01"). Built from the Blackwater Station spec's blockout, then re-laid out
  by the owner: bay / control room / pump hall + hoist booth / damaged corridor / maintenance pit / service tunnel.
  - The wrench unbolts salvage and cranks valves.
  - The 450 kg motor starts down in the pit. The overhead hoist, driven from a raised booth with a window, lifts it out
    through a gap in the pit railing onto a shopping-cart-style trolley in the hall.
  - Two routes out: the short corridor (needs a support jack from the pit), or, if it collapses, the hard way: back down
    into the pit and out through the service tunnel (tight turn, debris, floods, a ramp that needs two pushers).
  - Second chance: if the corridor collapses under the motor, the corridor hoist (rail under the corridor ceiling, void
    -> hall) lifts the motor, and the trolley by its deck lug, back out of the wreck.
  - The damaged corridor warns without labels, scaled by load / safe load: weight coming on makes it settle (creak,
    crunch, dust), it creaks under load, cracks near the limit, pours grit and trembles when overloaded. Overloaded, a
    team has a few seconds to back off and save it.
  - Rising water and a rupturable water main, condition-based salvage value, partial extraction, truck departure,
    station failure at 15 min.
  - Sound everywhere it matters, from CC0 recordings, driven by replicated state (every player hears the same),
    including everyone's footsteps (concrete / shallow water / wading).
- **The Flooded Reactor** (first prototype, GDD §8): winch / pressure tool, jammed gate, lift extraction.

Tests, all passing on `main`:
- `tests/blackwater_test.gd`: 140 checks.
- `tests/smoke_test.gd`: 29 checks.
- `tests/blackwater_net_test.gd` and `tests/net_test.gd`: host and client agree, over localhost ENet (including how
  many footsteps each hears from the client).

## Recently settled (don't reopen without the owner)
- Blackwater layout: the owner's revision of the spec drawing (motor in the pit, hoist booth over the hall, service tunnel
  as the fallback route). Both doors into the pump hall stay 1 m, so the loaded trolley must take the corridor or the
  tunnel. The old pit-to-corridor west ramp is gone.
- Minimal text: briefing hides on entering the station, instructions in aim prompts. Labels (2026-10-26, the owner's
  calls): salvage shows name + value within 5 m (no condition %); CONTROL ROOM, PUMP HALL and HOIST CONTROL are painted
  on walls; every other sign, the water gauges, valve readouts, the hoist's kN (world and HUD), the corridor's stress
  signs and the truck / deposit zone labels are gone. Name tags and the damage pop stay. Players should discover the
  layout (idea for later: a station map you can buy before a run).
- The trolley's feel is final:
  - held rigidly like a shopping cart, steered with the mouse or A/D (A/D turns, it doesn't side-step)
  - cargo sticks to the deck
  - `deck_friction` 0.85, `push_torque` 1400
  - it must not copy R.E.P.O.'s cart
- Collision shapes match the meshes (motor, trolley handle, support jack).
- Blackwater is meant for a group: hard solo (hooking needs someone at the hook, the tunnel ramp needs two pushers) is
  accepted.
- The corridor's warnings and `overload_rate` 18 (~3.5 s to back off with a loaded trolley): the owner said "better".
- Sound: real recordings, not synthesised (the owner found the synth "lo-fi").
- Sound picks made by ear on the listening page (`tools/audition_sfx.py`, picks in
  `UNSTABLE_sound_packs/_audition/picks.json`). Kept as they were: concrete impacts, brake clunk, tremor, truck engine
  (quieter), trolley rolling (higher, much quieter), hum / room tone / pit water (much quieter), drips (quieter).

## Blockers / risks
- No hard blockers.
- Never tested on two real machines or with 3–4 players (localhost only). Remote-player smoothing is untested.
- A careful hoist can still knock the motor's condition in some runs: the test passes only because the random
  sequence repeats (cosmetic sounds once shifted it, and the check failed at 49%). Look at it when tuning the hoist.
- Sounds were chosen by ear on the listening page, not yet in play. Volume cuts were judged there, not in the game's mix.

## Next steps (owner's call on order)
1. **Debris feel (built 2026-10-27; the trolley handle part is next, see "Pick up here").** The owner plays it: is 300 kg·m/s the right hit to make you let go, and is the
   crush damage on salvage too much or too little? Tuning: `lose_grip_momentum` on the crew, `fragility` /
   `damage_threshold` on each salvage.
2. **Sound tweaking.** Every slot picked by ear on the listening page; `chain_loop` and `deck_groan` came from
   Freesound (CC0). Left: the owner listens in play and asks for changes. How to change one:
   - edit its source in `tools/build_sfx.py` (or drop a `.wav` with the slot's name into `audio/sfx/`), then rebuild:
     the packs are at `C:\Users\XPC\Documents\Godot\UNSTABLE_sound_packs\` (`pip install soundfile numpy`,
     `python tools/build_sfx.py C:/Users/XPC/Documents/Godot/UNSTABLE_sound_packs`);
   - to offer choices, add options to `SLOTS` in `tools/audition_sfx.py` and run it (see `audio/sfx/CREDITS.md`);
   - volume: one-shots via `peak_db` in the build; loops via the node's `full_db` (the build's `norm_rms` caps peaks, so
     lowering a loop's level there can do nothing);
   - new `.wav` files need `compress/mode=0` (and `edit/loop_mode=2` for `*_loop`) in their `.import`;
   - volume/pitch per node: `full_db`, `pitch_low`/`pitch_high` (LoopSound), `pitch_scale` (one-shots).
   Not covered yet: the swing door, the reactor's pressure network.
3. Network readiness: a lag/packet-loss test, and a player disconnecting mid-run.
4. Playtest Blackwater (ideally online) and tune from feel:
   - the new layout: hoisting from the booth, the tunnel route's difficulty (debris, ramp, flooding)
   - hoist braking and swing
   - corridor tolerance
   - fragility and damage thresholds
   - flood rates
5. The spec's deferred tool: ratchet straps for the trolley. Also an emergency drain pump.
6. Low-poly art and a lighting pass.

## Sources
- GDD v0.1: `C:\Users\XPC\Downloads\UNSTABLE_Game_Design_Document.pdf`.
- Codecks backlog pack: `C:\Users\XPC\Downloads\UNSTABLE_Codecks_Import_Pack\`.
- Blackwater Station spec: the owner's ChatGPT conversation
  `https://chatgpt.com/share/6ad802e0-2b30-83e8-8fbd-deff1d1689fe`. WebFetch only shows the page title. Download the
  HTML and JSON-decode the `enqueue("…")` stream to read it.
