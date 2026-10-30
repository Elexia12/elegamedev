# UNSTABLE — progress

_Last updated 2026-10-30 (see `git log` on `main` for the latest change: 846b933, the hoist unhook)._

## Pick up here (next session)
Nothing is half-built. Everything below is committed on `main`, and all four test suites pass (Blackwater 177, smoke 29,
both network tests agree). Start by asking the owner for their results on this list, then act on them.

**The owner's missing steps** (play `main` from `C:\Users\XPC\Documents\Godot\elegamedev`):
1. **Not yet played: the hoist unhook change** (the last thing built). Hook the motor, lift it, then have someone who
   can reach the hook press [E] while it still hangs. It should drop, losing condition from the fall. From the booth
   you still can't reach the hook down in the pit.
2. **Answer the open question about straps and the hoist.** "Hoist: yes" was built as: hooking strapped cargo lifts the
   whole trolley with it. If the owner meant "the hoist pulls the cargo out of the straps", change the strapped
   `continue` in `Trolley._cargo` so a hook on the cargo releases it.
3. **Judge the feel** of the trolley work built 2026-10-29 (the straps themselves are confirmed working):
   - unstrapped cargo: stays on through normal handling (spinning, stopping), slides off on the tunnel ramp;
   - losing the handle over a ledge or past 45° of tip, and righting it alone with [E] + [R] (should that need two?);
   - a runaway trolley dragging you (empty: barely; with the motor: about 0.7 m);
   - debris: a 300 kg·m/s hit makes you drop everything; rubble crushes loose salvage (bolted salvage is spared).
   Tuning knobs are in "Next steps" 1.

**Then (Claude), in this order unless the owner says otherwise:**
1. Apply the owner's answers: tune the exports they mention, and change the straps/hoist behaviour if step 2 asks for it.
2. Close the test gaps from the straps work: a client sees the straps go on (extend `tests/blackwater_net_test.gd`),
   and a hoist lifts a strapped trolley with its load (`tests/blackwater_test.gd`).
3. Carry on with "Next steps" below (sound in play, network readiness, the drain pump).

Done 2026-10-29, the owner's call: **anyone who can reach the hook can unhook it**, even while the load hangs (it
drops; the fall costs condition as usual). The old "rest it on something first" rule (`unhook_share`) is gone.
Test: the hoist lifts the empty trolley by its deck lug, a teammate beside it unhooks it in mid-air, and it drops.
The owner confirmed the straps work in play.

Done 2026-10-29, ratchet straps (the owner's design: a tool, 1 s, the hoist can lift strapped cargo, straps visible):
- The STRAPS tool ([2] in Blackwater, next to the wrench; `strap_tool.gd`). Hold LMB on the trolley, its handle or its
  load for `Trolley.strap_time` (1 s; two crew halve it): everything resting on the deck is strapped down. Again to undo.
  The wrench's ratchet loop plays while ratcheting (`StrapSound`).
- Strapped cargo never slides, stays on if the trolley tips, and a hoist (or hands) moving it moves the trolley with it.
  "The hoist can lift strapped cargo" was read as lifting the whole trolley+load (open question, see "Pick up here").
- Visible straps: two blue ribbons pulled tight over the load's collision shapes (rays + convex hull), on every peer.
  Checked in a screenshot: they hug the round motor from deck edge to deck edge.
- Fixed on the way: clients couldn't see the trolley's load (their props are frozen copies), so remote pushers always
  walked at the empty-trolley speed. The load mass is replicated now.
- Not covered by a test: a client seeing straps go on (the net test runs the replication with nothing strapped), and a
  hoist actually lifting a strapped trolley.

Done 2026-10-29, cargo slides again, balanced (owner's ask): `Trolley._grip_needed` works out the grip each load needs,
counting slopes and bumps. `deck_friction` 0.36 (static) is above everything normal handling needs, and
`slide_friction` 0.25 (sliding) is below the tunnel ramp's slope. Measured with the motor on: spin on the spot 0.14,
abrupt spin reversal 0.33, dead stop 0.27, pushing up the ramp up to 0.43. Before, the grip was 0.85 g of horizontal
acceleration only, so the motor was effectively glued on. Ramming the door now slides it 0.23 m.

Done 2026-10-29, from the owner's bug report (a trolley that fell off a ramp could never be righted, and falling off a
ramp while pushing didn't make you let go):
- **You lose the handle** when it moves more than `release_height` (0.7 m) up or down from where it was when you took it
  (the trolley drops off a ledge, or you do), or when the trolley tips past `tip_angle` (45°). Before, only the
  horizontal distance counted, so you stayed attached through any drop.
- **On its side** the trolley drops all its cargo, can't be pushed, and can be grabbed like a heavy prop: [E], then [R]
  upright, and one person stands the empty trolley back on its wheels (the aim prompt says "then [R] to stand it up").
- Test: "The trolley over a ledge" in `tests/blackwater_test.gd` pushes it through the pit railing gap.
- For the owner to judge: should righting it take two people? Is 0.7 m / 45° right? A loaded trolley that tips loses
  its cargo; the motor then has to be hoisted back on.
- **A runaway trolley pulls you** (the owner asked: pull before the link breaks, based on the trolley and its load).
  The host's hold force on the trolley, reversed, is replicated per pusher (`Trolley.pulls`). Your feet brace up to
  `CrewMember.foot_grip` (600 N, none in the air), and the rest drags you toward it (`body_mass` 80 kg). Only pulls
  toward the trolley count, so pushing feels the same as before. Test: kicked away at 2.5 m/s, the empty trolley moves you
  0.12 m, the one carrying the motor drags you 0.69 m, and you keep hold. This replaces the old one-way tether ("never
  dragged after it").

Done 2026-10-27 / 10-29, the owner's debris rules:
- **A hard hit makes you let go.** Rubble (any prop) hitting a crew member with 300 kg·m/s or more
  (`CrewMember.lose_grip_momentum`: 60 kg falling from more than ~1.3 m; a thrown crate is ~200) drops what they carry,
  knocks the wrench off the bolt (the bolt keeps its progress), and takes them off the hoist controls and the trolley
  handle (`Trolley.release_pusher`). A lighter knock still only shoves and stuns. A dazed player's wrench doesn't pick
  the next bolt back up while LMB stays held. All host side, in `CrewMember._lose_grip()`.
- **Debris crushes loose salvage.** `Prop.take_hit`: a "debris" prop striking salvage costs condition from its closing
  speed (scaled down when the debris is lighter). Before this, rubble on a 3 kg sensor cost ~2% (the sensor's own jolt
  is small); now ~26%. Owner's call: **bolted salvage takes no debris damage**, but water still damages it.
- Tests: the debris checks are in `tests/blackwater_test.gd` (search "Debris:"). Helpers `_drop_rubble` /
  `_stow_rubble` at the bottom; `_drop_rubble` presets the rubble's velocity history, because a teleported prop
  otherwise registers a fake impact and its real hit is lost to the impact cooldown.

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
- `tests/blackwater_test.gd`: 177 checks.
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
  - `push_torque` 1400 (`deck_friction` was 0.85 here; on 2026-10-29 it became 0.36 static / 0.25 sliding)
  - additions the owner asked for (2026-10-29): you lose the handle over a ledge or when it tips, you can right it
    by hand, and a runaway pulls you after it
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
- A careful hoist can still knock the motor's condition in some runs. The check "careful hoisting costs nothing more" is
  flaky: on 2026-10-29 identical runs gave 41% (FAIL) and 44% (pass). If it fails alone, rerun before suspecting your
  change. Look at it when tuning the hoist.
- Sounds were chosen by ear on the listening page, not yet in play. Volume cuts were judged there, not in the game's mix.

## Next steps (owner's call on order)
1. **Debris and trolley feel (built 2026-10-27/29).** The owner plays them: is 300 kg·m/s the right hit to make you let
   go, and is the crush damage on salvage too much or too little? Tuning: `lose_grip_momentum` on the crew, `fragility` /
   `damage_threshold` on each salvage. Trolley: `release_height`, `tip_angle`, whether righting needs two people, and how hard a runaway pulls
   (`foot_grip`, `body_mass` on the crew; `push_force` caps it).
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
5. An emergency drain pump (the spec's other deferred tool; ratchet straps are done).
6. Low-poly art and a lighting pass.

## Sources
- GDD v0.1: `C:\Users\XPC\Downloads\UNSTABLE_Game_Design_Document.pdf`.
- Codecks backlog pack: `C:\Users\XPC\Downloads\UNSTABLE_Codecks_Import_Pack\`.
- Blackwater Station spec: the owner's ChatGPT conversation
  `https://chatgpt.com/share/6ad802e0-2b30-83e8-8fbd-deff1d1689fe`. WebFetch only shows the page title. Download the
  HTML and JSON-decode the `enqueue("…")` stream to read it.
