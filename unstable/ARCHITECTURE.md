# UNSTABLE — architecture and decisions

How the code is organised, and the decisions behind it that should hold. Level layouts, controls and scene trees are in
`README.md`; status and next steps are in `PROGRESS.md`.

## Session and levels
- `scenes/main.tscn` + `scripts/main.gd` run the session flow: menu → solo/host/join → mission → results → restart.
  `Main.missions` lists the levels in menu order (Blackwater first). The host instantiates its pick under `World`, and
  `MissionSpawner` replicates it to clients.
- `scripts/net.gd` (autoload `Net`) is a thin ENet wrapper. Solo uses `OfflineMultiplayerPeer` and runs the same code.

## Settings
`scripts/settings.gd` is the autoload "Settings" and the class `GameSettings`; scripts use `GameSettings.current`, never the autoload's
name, because a test loads class scripts (CrewMember, the HUD) before autoloads exist, and an autoload's name doesn't compile there.
It holds the bindings (InputMap, saved per action), mouse, video and volume, saves to `user://settings.cfg` on every change, and
applies them (`apply()`, then `changed`). **Text names default keys** ("[E]", "LMB", "W/S"); `GameSettings.current.keys()` swaps in
the bound ones, and the HUD, the pause menu and the main menu pass their text through it. A test run (`testing()`: a script is the
main loop) neither reads nor writes the file, so tests never depend on or change the player's settings; CrewVoice does the same.
The screen is `scenes/ui/settings_menu.tscn` (`SettingsMenu`), over whichever menu opened it.

## Proximity chat
`CrewVoice` (`Head/Voice` on the player). The owner's `Mic` player plays the microphone into the muted `Mic` bus; its capture effect hands it
back. 20 ms packets at 16 kHz, mu-law (8 bits a sample), go out by an `unreliable_ordered` RPC on the voice node; the host relays them (Godot's
server relay). Every other peer queues them, waits for `jitter` worth, and feeds an `AudioStreamGenerator` on `Speaker`, a 3D sound at the
head. Muffling is done on the listener's side, from a ray to the speaker (`attenuation_filter_cutoff_hz`). Only online: solo never opens the
microphone. Settings are static on `CrewVoice`, saved to `user://settings.cfg`. Headless runs have no microphone, so tests feed
`send_samples()` a made-up tone.

## Drawing between physics steps
Physics runs at 60 steps a second; screens can draw 240 frames. `physics/common/physics_interpolation` is on, so Godot draws physics-moved things
between steps. Without it, anything you keep in view while moving jumps every few frames and looks blurred. Rules that follow from it:
- **Your view is placed every drawn frame:** `Head/Camera3D` is `top_level` with interpolation off on the owning peer, and `CrewMember._process`
  puts it at the head's interpolated position, turned as far as the mouse has turned it. Mouse look stays instant. Your arms and tool ride the camera.
- **Turning you happens every drawn frame, never in a physics step:** the mouse (`_unhandled_input`) and A/D steering on the trolley
  (`CrewMember._process`, `steer_speed`). A turn in a physics step makes the whole view turn in jumps.
- **Your own arms aim at where things are drawn:** on the owning peer, `Hands._process` works grips out from the trolley's or carried
  item's interpolated transform, and your tool from the camera. Otherwise the hands sit still for a few frames and jump. Don't correct
  afterwards by moving a finished pose from physics to drawn: the offsets from the bar to the palm follow your view, which is already
  current, so they'd be turned twice (that was a sawtooth of 1 px a frame, then 3 px back).
- **A held tool's idle motion** (`Hands._idle`): breathing sway, and a step bob from distance walked, so every peer can do it from
  replicated positions. Scaled down while drawing it and while working it.
- **Loose ends** (`Dangle`): a node whose children swing when what it hangs from moves or turns (a spring with inertia, no gravity:
  it rests in its scene pose). Looks only. Used for the strap's hook.
- **Your own tool keeps out of walls** (`Hands._tool_clearance`, each physics step): rays from your eyes find how far down and back it
  must go so neither its tip (`tool_tip`) nor your hand is in a wall or a prop; `_process` eases it there.
- **Game logic uses the head, not the camera:** aim rays are on `Head`, and `Hands` works your tool's position out from the head. The camera is a
  fraction of a step away from where physics has you.
- **Anything moved every drawn frame turns interpolation off,** or it would be held back to the physics rate: the camera, `ToolModel`, and a client's
  copy of each prop (`Prop._ready`). To find where something is drawn this frame, use `get_global_transform_interpolated()` (another player's tool in
  their hand does).
- **After a teleport, call `reset_physics_interpolation()`,** or it's drawn sliding there (respawns, `Prop` resets).

## Exports keep scenes as text
`editor/export/convert_text_resources_to_binary` is **off in `project.godot`, on purpose**. With it on (Godot's default, 4.7.2), every
exported game silently lost the `PackedStringArray` values set in scenes on script properties: `Crew.loadout`, so every tool appeared;
`Main.mission_names`; `CrewTool.handles`. Running from the editor is unaffected, so tests and the editor can't see this kind of bug.
Why Godot drops them wasn't investigated. It was measured by exporting and printing the values.

## One generic Mission, one Contract per level
- The level root is `Mission` (`scripts/facility/mission.gd`). It only does three things: receive player requests,
  run the ending, and replicate state.
- **Decision:** everything level-specific lives in the `%Contract` child, a subclass of `scripts/facility/contract.gd`:
  `SalvageContract` so far. It owns the HUD status, objectives/manifest, banner, briefing, controls
  hint, how the run ends, and the results data. The HUD (`scripts/ui/hud.gd`) and the results screen only display
  what the Contract returns. New levels add a Contract; they don't touch Mission.
- **A `SalvageContract` is set up per level** ("What the job is" group): how many contract items are needed (`contract_needed`),
  what the results call them, extra deposit zones (`more_deposits`, all loading the same truck) and extra damaged decks that come
  down when the station fails (`more_corridors`). The defaults are Blackwater's, so it reads as it always did.
- `Crew.loadout` picks which of the player's tools a level hands out (Blackwater: Wrench and Straps).
- **Decision:** systems are editor-visible nodes, with tuning in `@export`s and reactions as signal connections in the
  `.tscn`. The owner reads the game through the scene tree.

## Networking: host-authoritative physics
- The host simulates all props and machines. Clients keep props frozen (kinematic) and interpolate toward replicated
  poses.
- Any node in group `net` implements `net_get()` / `net_set()`. `Mission` packs them all into one `net_state`
  snapshot, and `StateSync` replicates it **on change (reliable)**. Unreliable mode broke because the snapshot is
  bigger than one packet.
- Exception: each player's own movement is client-authoritative (their `Sync` node in `scenes/player/player.tscn`).
- Effects that every peer must show (damage sparks, the `−N cr` popup) are driven by replicated state (`Prop.hits`),
  not by RPCs.

## Input → effect
1. Owner input calls `Mission.send(action, …)`, an RPC to the host's `Mission.request()`, the single entry point.
2. `"use"`: the aimed node's `use(player, target)`. For an `InteractPoint` (`scripts/facility/interact_point.gd`) that
   is `handler()`, the point itself or its nearest ancestor with `use()`/`prompt_for()`. `prompt_for()` writes the HUD
   prompt. A Prop can offer `use_prompt()` / `use()` too (support jack, swing door, trolley).
3. `"drive"`: the movement keys of whoever holds a machine (group `machines`, e.g. `OverheadHoist`).
4. Held actions (grab, reel, blast, wrench) run on the host every physics frame, using that player's replicated aim
   (`CrewMember.set_hold` → `Hands` or the tool with that `hold_kinds()`).
5. Private feedback goes back through `IncidentLog` (`tell`, `end_hold`, `release_grab`), skipping disconnected peers.

## Props, damage and knock-on effects (`scripts/facility/prop.gd`)
- Salvage value = `value × condition`. An impact is the velocity change over the last 3 physics steps while in contact.
  It costs `(impact − damage_threshold) × fragility` percent.
- Every impact is passed to whatever was hit (`take_hit`): that's how the motor ruptures a `PipeRun` or stresses a
  `BridgeSlab`/`DamagedCorridor`.
- Debris (`role` "debris") crushes loose salvage it strikes: `Prop.take_hit` charges the debris's closing speed, scaled
  by debris mass / salvage mass when the debris is lighter. The salvage's own jolt can't see a crush (the floor stops it,
  and 60 kg barely slows on a 3 kg sensor). Both reports of one blow count once (`_damage` charges only what's harder
  than the last 0.25 s). Bolted (dormant) salvage is skipped; water still damages it.
- A prop hitting a crew member passes its momentum to `CrewMember.knock()`. At `lose_grip_momentum` (300 kg·m/s) or
  more, the host ends their grab and tool hold, releases any machine they operate and takes them off the trolley handle
  (`Trolley.release_pusher`), through the usual "release" / "hold_ended" events and the replicated `pushers`.
- A `DepositZone` secures salvage exactly once (`lock_secured`: frozen, moved onto the truck, value locked).
- **Falling off the map** (`Prop._fell_off_map`, y < -20): lets go of any trolley first, or the strap joint snaps the two together
  through the walls, then returns it to its start at rest. A `push_warning` names what fell and where.
- **Launches** (`Prop._undo_launch`, above `max_speed`, 30 m/s): crew can't be pushed, so a load forced into a crew member is shot out
  at up to Jolt's 500 m/s. It's put back at its last sane position and lets that crew member through until they're clear
  (`_forget_cleared_crew`), and a launch doesn't count as a hit (`_on_body_entered`). A "launched at" warning lists what it touched.
  Test teleports trigger it on purpose: the motor and trolley at z = -16.8 and the rubble are expected in the log.

## Physics rules learned the hard way
- **Size a force's gain by the body it's applied to.** Cargo is a separate rigid body, so a force on the 70 kg trolley
  scaled by trolley + 450 kg motor overshoots every step and jitters. Use the body's own mass/inertia, the pair's
  reduced mass for forces between two bodies, or "body + rigidly attached cargo". Keep `gain × dt` well under 1.
  Torques likewise: turn things as an angular acceleration times the body's real inertia tensor (`Hands._world_inertia`),
  never "× mass", or slim shapes (the jack's cylinder) spin up about their long axis.
- **Apply contact-like forces where the contact is** (deck friction at deck height, not at the cargo's centre).
- **Collision shapes match the visible mesh.** No invisible boxes (motor = cylinder on feet; trolley handle = posts +
  bar, with a separate aim-only `InteractPoint`). Held props ignore their holder's body (`Hands._sync_collision_exception`),
  and the trolley leaves held or hoisted cargo alone (`Trolley._lifted`).
- **Jolt solver settings** (`project.godot`): `penetration_slop` 0.002, `position_steps` 6, `velocity_steps` 15. With
  the defaults (2 cm slop, 2 position steps) the loaded trolley's wheels sank 3–5 cm into the floor while rolling,
  caught the side of the next floor piece (corridor slabs) and stopped dead, flinging the motor off.
- Pieces that fall into a gap must be able to: a collapsing `DamagedCorridor` shortens its slabs by `crumble` (shape and
  mesh), or they wedge between each other and the floor edges like an arch.
- **Don't push rigid bodies into crew or teleport one body of a jointed pair:** both make Jolt throw things (see Launches).
- Jolt areas don't detect **static**-frozen bodies: anything an Area must still see while frozen uses
  `FREEZE_MODE_KINEMATIC` (`support_jack.gd`).

## Machines and handling
- **Overhead hoist** (`overhead_hoist.gd`): the carriage accelerates gently and brakes hard, so stops swing the load.
  Its controls (the `Pendant` node) can sit anywhere; [E] on the hook still needs you next to it, so in Blackwater (booth
  far above the pit) hooking and unhooking takes a teammate.
  The chain is a one-sided spring whose damping acts on the stretch rate *minus* the payout rate, so lowering at a
  steady speed isn't resisted. Anyone who reaches the hook can unhook it, hanging or not (the owner's call,
  2026-10-29: there used to be a "resting on something" rule, `unhook_share`); a hanging load just drops.
- **Trolley** (`trolley.gd`) handles like a shopping cart:
  - While held, a capped controller holds its position *along its length* and its heading to the pusher's. It is never
    shoved sideways.
  - The pusher is tethered (`CrewMember._tether_to`): you're stopped and lined up, and your yaw is kept within 12° of the
    cart's heading. Holding back a trolley that runs away pulls you after it: the host replicates each pusher's
    `Trolley.pulls` (the reverse of the hold force on the trolley, so it scales with trolley + stuck cargo and is capped
    by `push_force`). On the owner, the part pulling you towards the trolley, less `foot_grip` (0 in the air), drags
    you (`_dragged`, over `body_mass`). Letting go keeps that speed. Pushing feel is unchanged: the backwards reaction
    is ignored. Those corrections are wall-checked moves (`_shift`), never
    teleports through walls. Two pushers hold the handle `grip_spread` either side of its middle (bodies are 0.7 m wide).
  - Wheel forces only act while a wheel touches something (`_on_wheels`): a trolley hanging from a hoist doesn't "grip".
  - A pusher loses the handle when it gets `release_distance` away horizontally, moves `release_height` (0.7 m) up or
    down from where it sat when they took it (`_grip_height`: a ledge, either way), or the trolley tips past
    `tip_angle`. Tipped, it releases all cargo, refuses the handle, and `is_grabbable()` turns true: crew right it with
    the ordinary grab and [R] upright (`Hands` align torque), no special righting action.
  - Fixed wheels at the handle end, casters at the far end.
  - **Cargo sticks** via a `Generic6DOFJoint3D` (static friction, no contact jitter). `Trolley._grip_needed` gives the
    friction coefficient it needs: the part of (deck acceleration under it − gravity) along the deck, over the part
    pressing it in. So slopes and bumps count, not only horizontal acceleration. The deck's acceleration is measured on
    the trolley body at the cargo's spot, smoothed over ~0.1 s (the jointed cargo's own velocity jitters, which read as
    0.12 at rest). It breaks loose above `deck_friction` (static, 0.36), or when the hoist or hands lift it. Loose cargo
    slides with `slide_friction` (0.25, below the 17° ramp's tan 0.31) and re-sticks once settled, but only on a slope
    gentler than that. The deck's physics material is frictionless: all deck friction is these forces and the joint.
    Measured needs with the motor on: idle 0.06, walking 0.15, spin on the spot 0.14, dead stop 0.27, abrupt spin
    reversal 0.33, two pushers up the tunnel ramp up to 0.43. `grip_need` exposes the current value for tests and tuning. Only bodies touching the deck's top, centred over it, count as cargo
    (`Trolley._resting_on_deck`): cargo that fell off and got rolled onto is never glued back on.
  - **Straps** (`Trolley.strapped`, replicated as mission paths): strapped cargo keeps its joint whatever
    `_grip_needed`, `_lifted` or `is_upright` say, so a hoist lifting it lifts the trolley too. Only unstrapping,
    `release_cargo` (a deposit's `lock_secured`) or the body going away frees it. `work_straps` is the ratcheting:
    `strap_time` of work, added by every StrapTool on it each step, reset when nobody worked it last step.
    `_fit_straps` (every peer, when `strapped` changes) lays each band over the load: rays around the cross-section at
    the band's x hit the load's collision shapes, and the upper convex hull from deck edge to deck edge becomes a
    ribbon `ArrayMesh` on the scene's `Straps/BandA|B` MeshInstance3Ds.
  - Clients' props are frozen copies, which `cargo()` (overlapping non-frozen bodies) can't see, so the host replicates
    the load mass (`cargo_mass()` on clients) and `carries()` tests the geometry. This also fixed remote pushers walking
    at the empty-trolley speed with the motor on.
- **Straps** (`strap_tool.gd`): hold kind "strap" on a Trolley (aimed at it, its handle's Grip, or anything it
  `carries()`). Tools can add to a Prop's aim prompt with `CrewTool.prop_prompt` (the trolley's `prompt_for` appends
  it too, for its Grip zone).
- **Wrench** (`wrench_tool.gd`) unscrews a `Mounting`'s bolts one at a time and cranks valves. Each `Bolt`
  (`bolt.tscn`, under Mounting/Bolts) is its own aim target with its own progress; one wrench per bolt, so two people
  on two bolts work in parallel; a tremor knocks the wrench off and undoes part of that bolt. The Mounting replicates
  every bolt's progress and frees its item when the last one is out. A bolt only turns and backs out, then hides: the
  stand-in for a per-bolt unscrew animation, which should stay visual (no loose physics bolts left lying around).

## Sound
- **Decision:** every sound is driven by replicated state, on every peer, the same way the visuals are. Nothing is sent
  as an RPC. Impacts use a replicated counter (`Prop.bumps` + `bump_strength`; the `ImpactSound` / `DamageSound`
  children play when it changes). Machines and hazards derive their sound from state they already replicate
  (hoist `vx`/`input`/`tension`, each bolt's `progress`, valve `opening`, pipe `ruptured`, corridor `stress`, `shake`).
- `LoopSound` (`scripts/audio/loop_sound.gd`) is a looping 3D player whose loudness and pitch follow a 0..1 `level`
  set by its owner each frame (or `constant_level` for room tone). Sound nodes live in the scenes, tuned in the Inspector.
- `Footsteps` (`scripts/audio/footsteps.gd`, on each crew member) steps from how far the body moved, not from input:
  remote players are only a replicated position, and this way every peer hears everyone's feet. The sound follows the
  water depth at the feet (dry / wet / wading). It rolls its own random pitch: cosmetic randomness must not draw from
  the global sequence, or it shifts tremors and impacts (and the tests' outcomes).
- The Master bus has a light reverb (`default_bus_layout.tres`): concrete rooms.
- **A 3D sound at zero distance from the listener goes to its maximum whatever its volume** (measured: -9 and -40 dB came out the
  same). Anything played at the camera must be a plain sound for its owner: `CrewMember._ready` disables attenuation on your own
  breathing; other players' stays 3D.
- Breathing (`Vitals.heavy`, `catching_breath`, replicated in steps): one sound at a time, from replicated state like the rest.
- Sound files are slots with stable names (`audio/sfx/<slot>.wav`, or `<slot>.tres` = an `AudioStreamRandomizer` of
  variations). Scenes reference slots, so swapping or rebuilding a sound never touches a scene. All import uncompressed.

## Presentation
- Text is minimal by design, so it feels like a game, not a diagram. In Blackwater: salvage with a value shows its
  name and value within `label_range` (a tooltip, no condition %); a few rooms a real facility would have named have it
  painted on the wall (shaded Label3D, no outline, always there); everything else is read from the world (water
  rising, the wheel turning, the corridor's warnings) or the aim prompt. No gauges, no stress or kN readouts. The
  briefing hides once you enter the station (`SalvageContract.briefing()`). Teammates' name tags and the `−120 cr`
  damage pop stay.
- The pause menu's controls line comes from `Contract.controls_hint()`.
- The HUD's `FaintBlur` (`shaders/faint_blur.gdshader`, reads the screen's mipmaps) sits below the rest of the HUD, so text stays sharp.

## Health and passing out
`Vitals` runs on the owning peer, like movement. Hits reach it through `_receive_knock` (an RPC to the owner); falls from
`CrewMember._move` (`Vitals.land`, from the speed you landed at); water from its own check of your head. A revive is a
host-to-owner private event (`IncidentLog.revive`, kind "revive"), checked for reach in `Mission.request`. At zero health you
pass out, whatever took it there. `knocked` and `hurts` (a count) are replicated by the player's `Sync`; every peer plays
`HurtSound` when `hurts` goes up, so everyone hears a hurt without a separate message. It was stamina until 2026-11-05 (every
effort drained it); that was removed as too punishing.

## Hands and holds
A player has one hold on the host at a time (`set_hold`): carrying, or a tool. A tool won't start while you carry anything.
`CrewMember.tool_out` (replicated) says whether a tool is out at all: you start empty-handed.
`Hands.both_hands` only decides where the item sits and which arms show. A carried item stays a real physics body on a spring
to `Hands._hand_spot`: never parent it to the player, or it stops colliding with the world. On a client only, the owner draws
their own carried item at their hands (`Prop.local_hold`) instead of waiting for the host's position, which trailed by 0.6 m.
Lifting strength adds up across `Prop.carriers`. A shared load sits between its carriers, not in anyone's hands, so the host drops a carrier
whose hands are out of reach of it (`Hands.grip_reach`, measured out from the body's knee-to-eye line by `grip_distance()`, after
`overreach_time`; `take_hold_time` to step in after grabbing).

## The crew's body and hands
Two views of one crew member, both visual only, posed in `Hands._process` from replicated state (`held_path`, `tool_out`, `pushers`):
- **Your own view:** `Head/ArmL`, `ArmR`, `Head/ToolModel`, on `CrewMember.FIRST_PERSON_LAYER` (value 4). Only for their owner; the
  arm is stretched to fit (`arm_reach`), since it starts off screen. The tool sits further out than a real arm reaches.
- **What others see:** `Body` (`scenes/player/crew_body.tscn`, `CrewBody`), primitive meshes on a Node3D pivot at every joint. Your own
  is on `CrewBody.HIDDEN_LAYER` (2), which player cameras hide; a `Mirror` camera shows it and hides layer 3. Keep it this way round:
  all bodies once sat on layer 2, so nobody could see anybody. Another player's tool is moved into their body's hand.
- **One hand scene** (`scenes/player/crew_hand.tscn`, `CrewHand`) serves both, so they can't drift apart. Origin at the wrist, fingers
  down -Y, palm facing -Z, thumb on +X: a right hand. A left hand is the same scene with X scale -1. `curl` closes it.
- **Grips:** `Hands._find_grips` rays each physics step against the item's collision shapes and keeps the spot in the item's space, so
  hands stay on it between steps. `_palm_on` lays a hand flat on a surface; `_curl_around` feels at the fingertips for how far to close.
  Rays need physics state, so they run in `_physics_process`, and `_process` only reads the result.
- **Working a tool** (`Hands._work_stroke`): from the replicated `CrewMember.working`, every peer swings the tool around its
  `CrewTool.work_pivot` and turns its `work_part`; the hand follows because it's posed from the tool.
- **Taking a tool out** (`Hands._update_draw`): `CrewMember.tool` and `tool_out` change at once, so tools work at once. `Hands._tool_in_hand`
  and `_draw` (a spring, 0 to 1) catch up for looks, one tool down before the next comes up, worked out on each peer from replicated state.
  Show a tool's model through `Hands.shown_tool()`, not `current_tool()`, or it swaps mid-animation.
- **Animation is procedural** (`CrewBody.animate`, called from `CrewMember._update_visuals`): from how far the body really moved, so a
  remote player, who's only a replicated position, animates the same with nothing extra sent. `_solve_arm` is two-bone reaching.
- **Ragdoll** (`scenes/player/crew_ragdoll.tscn`, `CrewRagdoll`): when passed out, 11 light parts (under 8 kg) joined at the body's joints,
  and the pivots follow them. Cosmetic and local to each peer, on collision layer 6 (value 32), which nothing else reads, so it's no
  corridor load or cargo. It collides with world and props, but it's too light to shove a prop or start a launch. Hinges turn about
  their Z, set to the limb's X; a hinge's angle is minus the joint's `rotation.x`, so knee limits are positive and elbow limits negative.
  Getting up (`_end_ragdoll`, `_blend_rise`): the walking pose only turns joints, so anything it doesn't set must be restored
  explicitly: pivots go back to `_pivot_homes`, and the head is posed from scratch. Forgetting this left the head down.

## Mirror
`scenes/components/mirror.tscn`, `Mirror`: a reusable real mirror, in no level at the moment. A camera in a `SubViewport`, reflected behind the glass, using an
off-axis frustum through the glass's edges, starting at the glass. The picture is flipped on the quad's UVs. It renders only while
someone is within `active_distance` in front of it, since it draws the scene twice.

## Collision layers (values)
1 world, 2 crew, 4 props, 8 interact points, 32 ragdoll parts (set in `CrewRagdoll`; the scene's parts say 0). Render layers: 2 your own body (hidden from player
cameras), 4 your own first-person arms and tool (hidden from mirrors).
