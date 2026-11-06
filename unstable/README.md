# UNSTABLE — prototype

Greybox prototype of an online co-op physics salvage game, built in Godot 4.7 (Jolt):

- **Blackwater Station** (prototype 01): an insurance salvage job in a flooding pumping station.
  Built from the *Blackwater Station: Interaction and Implementation Specification*.
- **Blackwater Station 2.0**: the same station with an east wing and more to salvage (below).

> The environment is the enemy, physics is the puzzle, and cooperation is the solution — until cooperation becomes the problem.

Everything in the facility is a physical object. You solve problems by pushing, pulling, lifting and wedging things,
and the collapse happens *to* you: the floor shakes, water rises, and the floor you're standing on gives way.

## Run

- Open `unstable/` in Godot 4.7 and press F5. Pick a **Mission**, then **Play solo**, **Host**, or **Join** (IP, port 24565).
  Clients get whichever mission the host runs.
- Command-line shortcuts: `-- --solo`, `-- --host`, `-- --join=192.168.1.20`, `-- --mission=1` (Blackwater 2.0).
- Two-machine test: one player hosts (forward UDP 24565 if not on LAN), the other joins by IP.
- To send someone the game: Project > Export > Export Project (preset "Windows Desktop", one `UNSTABLE.exe` with everything in it; git ignores it). Both players need the same build.

---

## Blackwater Station

*Four underqualified salvage workers try to remove expensive industrial equipment from a flooding pumping station.*

A short briefing on screen explains the job; it disappears once you walk into the station ([Tab] shows the manifest any
time). Recover what you can, then leave in the truck. Anything you secure gets paid, at whatever condition it's in when you
secure it. There are almost no labels: salvage shows its name and value when you're close, a few rooms have their name
painted on the wall, and the aim prompt tells you what [E] or the wrench will do.

**The layout** (north at the top). It started from the spec's blockout; the owner then moved the motor down into the
pit, put the hoist controls in a booth, and added the service tunnel:
```
+--------------- A  EXTRACTION BAY ----------------+-tunnel exit-+   truck, deposit zone, support jacks
+--opening--+-----------------1 m door--[BOOTH]----+      |      |
| B CONTROL |  C PUMP HALL          hoist   stair  |   F  |      |
|   ROOM   1 m door  trolley          rail     |   |SERVICE      |
|  (VFD)    |   ~~~ water main ~~~~~~~~|~~~~~~~~  |TUNNEL|ramp   |
+--opening--+                          |        |  |      |      |
| D DAMAGED CORRIDOR  -> into the hall |        |  |      |      |
+-----------+---ramp----+--rail--gap---|--------+  |      |      |
| E LOWER MAINTENANCE PIT (floods first)  [MOTOR]  door--annex   |
+----------------------------------------------------------------+
```
The **motor sits on its pump base down in the pit**, under the hoist rail. The rail runs north–south, from over the
motor, through a gap in the pit railing, to over the trolley in the hall. The hoist is driven from the **booth**, a raised
room in the hall's north-east corner up a stair along the east wall; its window looks straight down the rail.

The loaded trolley fits neither 1 m door, so the motor goes out one of two ways:
- **Short:** hall → across the corridor's cracked deck → control room → bay. The deck only holds ~280 kg unless a support
  jack holds it up from the pit below.
- **Hard (if the corridor fails):** hall → ramp down into the pit → east through a doorway into the **service tunnel** →
  a tight turn in its annex → a narrow passage (debris crates to drag aside, and it floods with the pit) → a steep 17°
  ramp up into the bay's east end. One person can't push the loaded trolley up that ramp; two can. Going down the hall
  ramp, one person can't hold it back either.

| Salvage | Where | Value | The problem |
|---|---|---|---|
| **VFD power module** (contract) | control room, bolted in its drive cabinet | 1,000 cr | Fragile: knocks and water ruin it. One person can carry it, slowly. |
| **Pump motor** (jackpot) | the pit, bolted to its pump base under the hoist rail | 1,800 cr | 450 kg: too heavy to carry. Hoist it up onto the trolley, push the trolley out. |
| **Pressure transmitters** ×4 (bonus) | the maintenance pit | 150 cr each | Easy to carry, but the pit floods first. |

### Controls

| Input | Action |
|---|---|
| WASD / Shift / Space | Move / sprint / jump (hold Space to swim up) |
| E | Grab / let go (light things are carried, heavy things dragged). Use things: the hoist controls, the hook, a support jack, a door, the truck. On a teammate who passed out: revive them |
| R when you've passed out | Get up, when you're alone in the mission |
| Talk / V | Proximity chat, online: an open mic by default; with "Push to talk" on (Settings > Audio), hold V. Wear headphones |

Every key above can be changed in **Settings** (main menu or pause menu): Controls lists every action with a key and a second
key (click one, press the new key; right-click clears it; taking a key another action uses swaps them; "Reset keys to default").
The prompts follow: rebind grab to F and the game says "[F]". Mouse: sensitivity, invert. Video: window mode, VSync, a frame
rate cap, field of view. Audio: volume, voice chat volume, microphone, push to talk. Saved to `user://settings.cfg`.
| RMB while holding | Throw it |
| A tool's number | Take it out; again to put it away. You start with empty hands, and tools need to be out to use them |
| R while holding | Turn it: free → upright → flat (stand a support jack up) |
| **Wrench [1]** | Hold LMB on a bolt to unscrew it (stay on it; keep LMB held and move to the next). On a valve wheel: hold LMB to crank it shut, RMB to crank it open |
| **Straps [2]** | Hold LMB on the trolley or its load for a second to strap the load down; again to undo the straps |
| Hoist controls (booth) | [E] takes the controls. Then A/D run the carriage along the rail, W raises, S lowers, [E] lets go. Look around freely while you drive |
| Trolley | [E] takes the handle. Walk to push; turn with the mouse or A/D to steer; [E] lets go |
| Tab | Salvage manifest (condition, value, where each item is) |
| Esc | Menu (the station keeps running) |

### How the run works

- **Unbolting.** Salvage starts bolted in place (a `Mounting`) by four bolts. Aim the wrench at one bolt and hold LMB: it
  turns, backs out and is gone (1 s each on the VFD, 1.5 s on the motor, 0.4 s on a sensor). The item comes free when
  the last bolt is out. One wrench per bolt, so two people on two bolts work in parallel. Keep LMB held and slide onto
  the next bolt to carry on. A tremor knocks the wrench off and undoes part of that bolt.
- **Health.** A bar at the bottom of the screen. Hits hurt (rubble, a swinging motor, a thrown crate), falls hurt (from about
  2.5 m up; landing in deep water doesn't), and so does water over your head (about 10 s of air). Everyone hears a hit sound
  when someone gets hurt, from where they are. Six seconds after you were last hurt it slowly comes back. Badly hurt, you
  breathe hard (players near you hear it) and the view closes in and blurs. At zero, whatever took it there, you pass out
  where you stand and drop everything. A teammate revives you with [E] (alone: [R]), or you come round after 30 s.
  Underwater you respawn at the start after 30 s instead. Effort costs nothing: sprinting, carrying and pushing are free.
- **In your hands.** What you carry alone sits in your hands: small things (the sensors) in one, bigger or heavier things in
  both, turning with you. Carrying anything, you can't use or change tools. Look down before letting go to set something down gently.
- **Lifting together.** Everyone holding the same thing adds their strength (58 kg each). Let go, and it may be too much
  for whoever is left.
- **Debris.** Rubble that hits you hard (60 kg falling from more than ~1.3 m) knocks everything out of your hands: what
  you carry drops, the wrench comes off its bolt, your hands come off the hoist controls and the trolley handle. A light knock only shoves you.
  Debris landing on loose salvage crushes it (it costs condition). Bolted-in salvage is safe from debris, but not from water.
- **Condition.** Every piece of salvage has a condition, and its value is base × condition. A hard impact costs
  (impact speed − threshold) × fragility percent. You see sparks, a floating `−120 cr`, and the lower value when you're next to it.
  Gentle handling costs nothing. The VFD also loses value fast underwater. When you carry something fragile, look down
  before letting go: then it's set down instead of dropped.
- **The hoist.** A fixed overhead hoist runs on a rail from over the motor in the pit to over the trolley in the hall. One
  crew member drives it from the booth, watching through the window. The hook only reaches the motor's orange lifting
  eye down in the pit, so a teammate down there has to hook it ([E] on the hook), and someone on the hall floor unhooks it
  at the trolley. Anyone who can reach the hook can unhook it, even with the load hanging: then it drops (and a drop
  costs condition). The carriage accelerates gently and brakes hard,
  so stopping makes the load swing. Haul the motor all the way up before moving it: the pit's floor edge and the **water
  main** (head height, across the hall between the pit and the trolley) are in the way. Swing it into the pipe and it bursts.
- **The trolley** starts in the hall under the north end of the hoist rail. It handles like a shopping cart. [E] takes the handle (two people can push together), [E] again lets
  go. While you hold it, it's held rigidly in front of you: walk and it goes where you walk, turn with the mouse and it
  turns with you. A/D step sideways and it comes with you, as far as its fixed wheels let it: an empty trolley slides
  across, one carrying the motor barely moves. The fixed wheels are at the handle end, the swivel
  casters at the far end. Your hands only have so much strength, so a loaded trolley is slow to get going, slow to turn
  and slow to stop, and you can't turn faster than it does. If it runs away from you (a heavy load rolling on, going
  over a ledge), holding it back pulls you after it: an empty one your feet can hold, one carrying the motor drags you.
  Let go and it rolls on a few metres, then stays put. The
  deck holds unstrapped cargo by friction only. Cargo resting on it *sticks* (static friction, `deck_friction`
  0.36: it's locked to the trolley and they move and turn as one, with no jitter) through walking, stopping and spinning
  it on the spot. A ram, or the shove of pushing it up the tunnel ramp, breaks it loose. Once loose it slides more
  easily (`slide_friction` 0.25) and sticks again when it settles, unless the slope keeps it going. Up the tunnel ramp
  the motor slides back against the handle and rides there. Lifting it (hoist, hands) unsticks it.
  You lose the handle if the trolley gets away from you: it drops off a ledge (or you do), or it tips over. On its side,
  cargo falls off and the trolley can't be pushed: grab it ([E]), then [R] to turn it upright, and it's back on its wheels.
- **Ratchet straps** (the STRAPS tool, [2]). Hold LMB on the trolley or its load: after a second of ratcheting
  (`strap_time`; two crew take half as long) everything resting on the deck is strapped down, and blue straps show over
  it. Strapped cargo never slides: not in a ram, on a ramp, or if the trolley tips. It leaves the deck only with the
  trolley: a hoist lifting a strapped load lifts the trolley too. Hold LMB on it again for a second to undo the straps
  (before hoisting the load off, or at the truck: securing it unstraps it).
- **The damaged corridor.** Its cracked deck spans a void over the pit. It warns by sound, dust and trembling, not text. It holds about
  280 kg: two crew are fine; the trolley with the motor is not. Extend a **support jack** (two in the bay) at the **jack
  point** in the void under it (walk in from the pit), and it holds 800 kg. A jack extends anywhere you stand it upright
  (its ram runs up to whatever is above, up to 3 m), but only on a jack point does it hold a deck up. A big impact on the deck can make the jack slip.
  **It warns you, without words, louder the closer you are to its limit:** weight coming on makes it settle under you
  (a stressed creak, a small crunch, dust shaken out of that slab - even for one person); it keeps creaking under load; near the limit it cracks (a snap, a puff of dust, the slab dips); over the limit it
  groans hard, cracks fast, grit and dust pour from the seams and the slabs tremble. The cracks in the slabs widen and
  multiply as stress builds, and stay. Overloaded, you have a few seconds (a loaded trolley: ~3.5 s) to back off: take
  the weight off in time and it holds, weaker than before. Slam something heavy onto it and it can go at once.
  At 100% stress the deck falls into the pit, and the only way out for the motor is the service tunnel.
- **Second chance: the corridor hoist.** If the deck collapses under the motor, the motor (and maybe the trolley) ends
  up down in the void, in the wreckage. A maintenance hoist runs under the corridor ceiling from over the void out into
  the hall, with its pendant at the corridor mouth. Its hook reaches anywhere in the void; a teammate climbs down over
  the fallen slabs (the void floods first) and hooks the motor. The trolley has a lifting lug in the middle of its deck,
  so the hoist can lift it out too. Set the trolley down in the hall, then the motor on it, and take the service tunnel.
- **Flooding.** One water level for the whole station, measured from the pit floor. It rises with seepage (faster as the
  station destabilises), through the **inlet valve** in the pit (hold LMB on its wheel to crank it shut, by hand or with
  the wrench; RMB opens it), and much faster through a
  burst pipe (the inlet valve shuts that off too). There are no gauges: you see it rise. Shallow water slows you, deep
  water wrecks electronics, critical water is over your head.
- **Doors.** The control room opens straight onto the bay. Its door to the pump hall is a heavy swing door: walk into it
  or [E] to push it open, and it swings back into whoever is on the other side.
- **Securing and leaving.** Leave salvage in the green **deposit zone** for a second, nearly still, and it's secured exactly
  once. It's loaded onto the truck and can't be damaged any more. [E] on the truck's ignition starts a 10 s departure (and
  [E] cancels it). Everyone in the bay leaves; anyone left inside costs a 250 cr rescue fee.
- **Station failure.** After 15 minutes the station fails: the corridor drops, water surges, the ceiling comes down, and
  the run ends with whatever you secured, minus rescue fees for everyone still inside. There's no countdown on screen:
  the station coming apart is the clock (harder, more frequent tremors, faster water, failing lights).
- **Results:** CONTRACT COMPLETE + JACKPOT / CONTRACT COMPLETE / PARTIAL SALVAGE / NOTHING RECOVERED, with the payout, each
  item's condition and value lost to damage, what was left behind, and the incident log.

### Sound

Everything you do makes the noise it should, and every player hears the same thing:
- Things that hit something clang, thud or crunch (louder the harder they hit); salvage that loses value crunches.
- The hoist motor whines (deeper under load), its chain rattles as it pays out, and the brake clunks when it stops.
- The trolley's wheels rumble with speed. The wrench ratchets on bolts and valves; each bolt clinks as it comes out.
- Water rushes from the inlet (louder the wider the valve is open); a burst pipe bangs, then hisses.
- The damaged corridor groans when weight comes on, creaks under load, cracks near its limit (grit pours from the
  seams when overloaded), and crashes down when it goes. The support jack ratchets up, clunks home against the deck,
  and springs loose when retracted or knocked out. Tremors rumble. The truck idles,
  then revs as it leaves. The hall and control room hum, the pit laps, the tunnel drips.
- Footsteps, yours and everyone else's: on concrete, splashing in shallow water, sloshing when wading. Faster steps
  when you run, short shuffling ones behind the trolley, a thud when you land.

The sounds are CC0 recordings from Kenney, OpenGameArt and Freesound (`audio/sfx/CREDITS.md`), trimmed, loudness-matched and
looped by `tools/build_sfx.py`. Impacts pick one of several variations each time. Replace any `.wav` with another
recording of the same name to change it. Loudness and pitch are tuned on each sound node (`full_db`, `pitch_low`/`pitch_high` on
`LoopSound`s).

### How it's built: read the scene tree

**`scenes/facility/blackwater_station.tscn`**
```
BlackwaterStation (Mission)
├─ Contract (SalvageContract)  the rules: briefing_text, HUD text, manifest, departure banner, results and payout
├─ MissionClock           15 min to station failure; instability raises seepage and tremors
├─ Tremors                shakes cameras, shoves props, knocks wrenches off bolts, drops Rubble
├─ IncidentLog, Crew (loadout = Wrench, Straps), StateSync, HUD, Environment
├─ Geometry               CSG greybox: bay, control room, hall + hoist booth and stair, corridor, pit + hall ramp,
│                         service tunnel (annex, passage, ramp); painted signs (CONTROL ROOM, PUMP HALL, HOIST CONTROL)
├─ Water
│  ├─ StationFlood        one FloodZone (base = pit floor) with Pit / Corridor / Hall / Control / Tunnel / Annex volumes
│  └─ WaterMain           inlet_flow through InletValve + leak_flow per burst PipeRun
├─ PumpHall
│  ├─ OverheadHoist       rail (north-south, pit -> hall), Carriage, Chain, Hook (+ Point), Pendant (+ Point) = the
│  │                      console in the booth (move it anywhere)
│  ├─ PumpMotor           450 kg Prop with a LiftingEye, down in the pit   MotorMounting (bolts, item = PumpMotor)
│  ├─ Trolley             FixedAxle (fixed wheels, handle end), Grip (aim zone), CargoArea (cargo that sticks),
│  │                      LiftingEye (flat lug mid-deck: a hoist can lift the trolley)
│  │                      Straps (BandA/B, shown over a strapped load), StrapSound
│  └─ WaterMainPipe       PipeRun: ruptures on a heavy hit
├─ ControlRoom            VfdModule + VfdMounting, HallDoor (SwingDoor: 1 m, turns about its hinge)
├─ DamagedCorridor        Slabs (BridgeSlab ×3, they crumble `crumble` m shorter when they fall), LoadArea, JackPoint
├─ CorridorHoist          OverheadHoist along the corridor (void -> hall), Pendant at the corridor mouth: the second chance
├─ Pit                    InletValve, InletGush, Transmitter1-4 + their Mountings
├─ Tunnel                 Debris1-3 (60 kg crates in the passage: drag them aside)
├─ Bay                    DepositZone (truck_bed = Truck/TruckBed), Truck (TruckDeparture: Ignition, yard = the bay,
│                         departed → Mission), SupportJack1-2
└─ Rubble
```
Tune it in the Inspector:
- Corridor: `tolerance`, `jack_bonus`, `slip_chance`, `overload_rate` (how long you have to back off), and the warning
  signs: `warn_from`, `max_crack_rate`.
- Hoist: `braking` vs `acceleration` (the swing), `sway_damping`.
- Salvage: `fragility` / `damage_threshold` on each prop.
- Water main: `inlet_flow`; the zone's `inflow`.
- Mountings: `bolt_time` (per bolt), `bolt_aim_radius`, `slip_loss`. Each `Bolt`: `backout`, `turns`.
- Text: `label_range` on props (salvage only); `show_label` on valves (off here).

**`scenes/player/player.tscn`** (one crew member)
```
Player (CrewMember)
├─ Body (CrewBody)        what others see: crew_body.tscn, a pivot at every joint, Ragdoll (crew_ragdoll.tscn), HandL/HandR (crew_hand.tscn)
├─ Head
│  ├─ InteractRay, GrabRay  what you aim at
│  ├─ Camera3D            your view, placed every drawn frame; your own arms and tool ride it:
│  │  ├─ ToolModel        Box (a tool with no model), WrenchModel, StrapsModel
│  │  └─ ArmL, ArmR       what you see of your own arms: Sleeve, Forearm, Hand (crew_hand.tscn)
│  └─ HeavyBreathSound, CatchBreathSound
├─ Tools                  Winch, Pressure, Wrench, Straps (the level's loadout picks them)
├─ Hands                  grab, carry, throw, turn; poses the arms
├─ Vitals                 health (the Damage group), passing out, breathing; HurtSound: everyone hears you get hurt
├─ Head/Voice             proximity chat (CrewVoice): Speaker (their voice, at the head), Mic (your microphone)
├─ Footsteps (FloorRay), NameLabel, Sync
```
Tune it in the Inspector:
- Health: `regen_rate`/`regen_delay`, and the `Damage` and `Passed Out` groups on `Vitals` (falls: `fall_safe_speed`, `fall_damage`).
- The trolley sideways (A/D): `side_force`, `side_dead_zone` on the trolley.
- Carrying: `one_hand_size` and the "In your hands" group on `Hands`. Sharing a load: `grip_reach`, `overreach_time`, `take_hold_time`.
  How far your own arms stretch: `arm_reach`.
- How a tool moves while you work it: the "Working it" group on `Tools/Wrench` and `Tools/Straps`.
- Hands on a valve wheel: the "Cranking a valve" group on `Hands`.
- How your tool keeps out of walls: the "Against walls" group on `Hands`. How it moves while held: "Holding a tool".
- How loose the strap's hook is: the `Hook` node (a `Dangle`) under `StrapsModel`. Taking out a tool: its "Taking a tool out" group.
- Animation: `Body`'s `Walking` and `Passing Out` groups. Fingers: `crew_hand.tscn`. Ragdoll: each part's mass and each joint's limits.
- Blur: `Faint From` on the HUD, `max_blur` in `shaders/faint_blur.gdshader`.

---

## Blackwater Station 2.0

The playtesters found Blackwater shallow, so 2.0 adds an east wing with more salvage and more ways to get it out, all from the
same parts. Everything in "How the run works" above still holds, including 15 minutes before the station fails.
```
+------------------------- A  EXTRACTION BAY (deposit zone 1 west, deposit zone 2 by the bridge) -----------------------+
+--opening--+--1 m door--[BOOTH]--+ tunnel exit +---------------------------| bridge mouth |---------------------------+
| B CONTROL | C PUMP HALL 1        |  F SERVICE  |                       H FLOODED BRIDGE  (channel below, jack point)     |
| ROOM  VFD |  hoist, trolley 1    |   TUNNEL    |  +----------------------| stair |---------------------------------+   |
| +platform |                      |   ramp      |  | G PUMP HALL 2   trolley 2   hoist 2 ===========  MEZZANINE   |   |
| VFD 2     |                      |             |  |   crates        stair up the mezzanine's west face  motor 2   |   |
+-----------+  D CORRIDOR          |   annex  door---  J SWITCHGEAR BASEMENT (floods with the pit)  ramp up to G     |   |
| E PIT  motor 1, sensors          |                 |  VFD 3 low on the south wall, a sensor                          |   |
+----------------------------------+                 +-----------------------------------------------------------------+---+
```
| Salvage | Where | The problem |
|---|---|---|
| **3 VFD power modules** (contract: secure 2) | the control room cabinet; a cabinet on a raised platform in the control room; the switchgear basement | Fragile. VFD 2 has to come down a stair. VFD 3 sits low in a basement that floods with the pit: get it out early. |
| **2 pump motors** (jackpot: either one) | the pit (as before); the mezzanine in pump hall 2 | Motor 1 is hoisted **up** out of the pit. Motor 2 is hooked on the mezzanine and **lowered** by hoist 2 onto trolley 2 on the floor (clear the railing and the stair on the way). |
| **6 sensors, 2 spare-part crates** (bonus) | the pit, the basement, the channel; pump hall 2 | The crates weigh 90 kg: two of you lift one, and stay close (`grip_reach`). |

Ways out for motor 2: across the **flooded bridge** (a second damaged deck: jack it from the channel below, down the narrow stair
beside it; the bay has three jacks now), or the long way: down the ramp into the basement, through the doorway into the tunnel
annex, and up the service tunnel ramp (two pushers). The station failing brings both damaged decks down.

The scene is `scenes/facility/blackwater_station_2.tscn`. It was first written from the original by `tools/make_blackwater2.py`
(read it for the coordinates); edit the scene directly now. Its test: `tests/blackwater2_test.gd`.

---

## How it's built

A level is one generic `Mission` with a level-specific `Contract`, host-authoritative physics and a single
replicated snapshot. See `ARCHITECTURE.md` for how input becomes an effect, the networking model, the damage model and
the physics rules the code follows.

## Tests

```
godot --headless --path . --fixed-fps 60 -s res://tests/blackwater_test.gd
godot --headless --path . --fixed-fps 60 -s res://tests/blackwater2_test.gd
```
`blackwater2_test.gd` checks what 2.0 adds: every new route can be walked, everything rests where it's placed, hoist 2 reaches
motor 2 and the trolley, the bridge gives way under a motor, the basement floods over VFD 3, and the contract counts 2 of 3 VFDs
from either deposit zone.

`blackwater_test.gd` plays a whole Blackwater run through `Mission.request()`, then a second run for the hazards. It
follows the spec's acceptance tests:
- unbolting (solo vs two wrenches, a tremor knocking the wrench off)
- ratchet straps: a jolt slides the unstrapped motor; strapped, it doesn't move; the prompt, the ratcheting sound, the
  visible straps, grabbing it doesn't pull it free, unstrapping
- debris: a hard hit knocks the wrench off, drops what you carry and takes you off the hoist and the trolley handle
  (a light one doesn't);
  it crushes a loose sensor but not a bolted one
- fragile carrying (gentle set-down vs a drop)
- securing exactly once, and cranking the inlet valve
- the hoist: the booth controls, hard braking, hooking the motor down in the pit (from the pit, not the booth), hauling it
  out, the swing and how it dies down, a burst pipe, a gentle set-down on the trolley
- pushing the trolley by its handle (tracking, staying at the handle, coasting after letting go), and cargo sliding in a crash
- a runaway trolley pulls you: the empty one barely, the one carrying the motor drags you after it
- unhooking a hanging load (the trolley, by its lug): it drops
- the trolley over a ledge (the pit railing gap): it falls, you lose the handle and stay up top; on its side it's
  grabbed and turned upright, then pushed again
- departure and the payout
- the corridor's warnings (groans, creaks, cracks, grit and dust when overloaded) and backing off in time saving it
- the swing door, the jack holding the corridor and slipping on impact, the corridor collapsing
- the second chance: the corridor hoist lifts the motor out of the collapsed corridor onto the trolley
- the service tunnel: one pusher can't get the loaded trolley up its ramp, two can
- station failure with a rescue fee
- health (hits, falls, water, healing, the hit sound), passing out and reviving; lifting together; carrying in your hands and what that blocks; tools taken out and put away
- the crew's body: seeing it, walking, the elbow, hands the right way round, fingers closing, palms on surfaces; the ragdoll and getting up
- breathing, the blur, the mirror component, a launched load put back

It runs one fixed random seed with no random tremors, so a failure means something changed. Add `-- --seed=N` to try others, which is
worth doing after physics changes (rare physics shows up there, and a few checks depend on chance).

```
godot --headless --path . -s res://tests/blackwater_net_test.gd -- --role=host   # then, in a second terminal:
godot --headless --path . -s res://tests/blackwater_net_test.gd -- --role=client
```
These check over real ENet sockets that a remote player can unbolt salvage, take the hoist pendant and drive it, carry something, lift
rubble with the host and be revived by them, and that both machines see the same hoist position and salvage condition.

## Status and next steps

See `PROGRESS.md`.
