# UNSTABLE — progress

_Last updated 2026-11-04. `git log` on `main` has the detail. This file is written for a fresh
session with no memory of the conversation: read this section, then `ARCHITECTURE.md` before changing code._

## Start here

### Newest: Blackwater Station 2.0, waiting on a playtest
Built 2026-11-05 because playtesters found the level shallow (README, "Blackwater Station 2.0"). It's the second mission in the menu;
the original stays as it was (its tests use it). **Nobody has played it yet:** Claude walked every route with a test bot and checked
reach, flooding and the contract, but not whether it's fun, too long, or too hard. Things the owner might want to change after
playing: the time (back to 15 minutes, the owner's call), needing 2 of 3 VFDs, the stair and ramp angles, and where things are. The layout's coordinates are in
`tools/make_blackwater2.py`; edit the scene itself from now on (re-running the script would overwrite edits). Not tested: pushing a
loaded trolley the long way (down the basement ramp, through the 2.5 m annex doorway, round into the tunnel), and a hoist 2
lowering run by players (the test checks the reach, not a full run).

### The blur when moving: much better, a little jitter left at very fast turns
The "trolley stutter" wasn't the trolley. The owner narrowed it down on 2026-11-05: **anything you keep in view while moving looks blurred** (a post, the
hoist controls, the trolley while steering); the trolley's movement itself feels fine. Cause, measured: the owner's screen draws at 240 Hz and physics
runs at 60, so positions changed every fourth frame while mouse look changed every frame. A post you track moved 3, 3, 3, then 14 px per frame, which the
eye smears. Fixed with physics interpolation and a view placed every drawn frame (see "Drawing between physics steps" in `ARCHITECTURE.md`); the same
post now moves about 5.7 px every frame. Hands on the trolley blurred too while steering: fixed the same day, in two goes (log). **The owner played it: "it's better", but they can still
see jitters at very fast speeds,** and will judge in a playtest with friends whether that's negligible. If not, start from a windowed probe
like the ones in the log (pushing while turning fast, logging the palm and the bar on screen every frame); the remaining jerk at 3 rad/s
was 0.65 px for 90% of frames. Things not yet ruled out: the hand's fingers and wrist (`CrewHand` eases its curl every frame), the arm's
reach limit, and the trolley's own turn lagging your view.
Not checked: how it looks to a joiner (other players' bodies come from the network), and with two players.

The owner said there were "several issues" from that test, and has so far reported three: this one, the tool crash and the reactor still in the
menu (both fixed). **Ask what else came up.** They also said nothing differed between what each player saw.

**State:** nothing is half-built. Everything is committed on `main`, and the working tree is clean apart from `../.claude/` and
`../.mcp.json`, which are the owner's and stay untracked. Tests on the default seed: Blackwater 365 checks, Blackwater 2.0 35, and the network test agrees. The owner tests by playing `main` in `C:\Users\XPC\Documents\Godot\elegamedev`, often with the editor open on it.

**What this session built, all played and approved by the owner unless noted:** stamina as the health bar, passing out and reviving,
lifting together, carried items in visible hands, tools you take out, the crew model and its procedural animation (from the
owner's girlfriend's design), a mirror, a limp ragdoll, real hands with curling fingers, breathing sounds, a fainting blur, a fix for
heavy loads being launched off crew members, and a repeatable Blackwater test. Details are in the log below.

**What the owner has said is good:** hands ("they're good!"), carrying, breathing sounds and volumes, the blur, the
trolley's handling, debris rules, the hoist unhook. All judged solo. The first real two-player test happened on 2026-11-04.

### Waiting on the owner (ask, don't assume)
1. **Re-export before the next test, and send the friend the new copy.** The `UNSTABLE.exe` from that test predates the export fix, so it still gives
   every tool and can crash whoever it plays with. Claude only tested the fix on one PC, so the next two-player test is its real check.
   Build the same version for both players, and if both use the export, this kind of editor-only difference can't hide.
2. **Her questions, on the sketch page:** the owner's girlfriend designed the players, and she asks: do crews already have their
   tools, do they buy them, or do they have a base, and which tools would they be? The game hands tools out per mission
   (`Crew.loadout`), with no buying or base. Her answer could shape a lot.
3. **Her view of the model:** the proportions, colours and skin tone (a placeholder) are Claude's guesses. The breathing valve and
   chin strap from her sketches were removed at the owner's request: only the goggles stay on the face.
4. **How it looked with two players:** did the owner judge the ragdoll falling, wading, other players' tools and arms, and the new tool animation?
5. **Rejoining:** the owner still has to test a player leaving and joining again (said 2026-11-05). They connect over Tailscale and don't want UPnP
   (decided). Steam stays the idea for release. Joining has no version check or password; both were mentioned, not asked for.
6. **Things offered, not asked for yet:** dragging a passed-out teammate out of the water; limp from big
   hits (ragdoll option B).

### Next, in the order Claude would do them (the owner decides)
0. **The blur when moving** (above): better; the owner judges what's left in a playtest.
1. **Network readiness:** a lag and packet-loss test, and a player disconnecting mid-run. Biggest remaining risk before anyone plays
   online. Check especially: a disconnect while carrying or pushing (`Hands._exit_tree` handles the carrier count; `Trolley.pushers`
   drops missing crew), and whether `net_state` (one reliable snapshot) holds up under loss.
2. **Proximity chat: built 2026-11-05, NOT TESTED by the owner yet** (log; they'll test it later, with friends). Next: they judge the sound,
   the gate and the delay.
   Possible follow-ups: the Opus plugin if the built-in compression sounds too rough or uses too much bandwidth; a level meter so you can see
   your mic works; voices weakening when you're out of breath (the north-star idea not built).
3. **"Careful hoisting costs nothing more"** (fails on seed 5, 38% lost; the owner hasn't seen this). Players may lose value for doing
   everything right. Look when tuning the hoist.
4. **Test gaps:** a client seeing straps go on, and a hoist lifting a strapped trolley; a wall holding back a client's carried item;
   a prop landing on a limp body; the pause menu's controls label (no test opens it, and nobody has looked at it).
5. Then "Next steps" further down: sound in play, the playtest, the drain pump, art, and making new levels easier.

### Known problems, not fixed
- **First-person wrench grip:** the back of the hand shows nearly edge-on, so you see the cuff and thumb, not a clear fist. Three
  attempts, then stopped: stills can't judge it, and the owner then said the hands are good. From outside it looks right. Tuning:
  `Hands.TOOL_FINGERS`, `TOOL_HAND_BACK`, and `Head/Camera3D/ToolModel`, `Head/Camera3D/ArmR` in the player scene.
- **The straps hide your hand** in first person: the roll is in the way.
- **Getting up after passing out** swings up fairly stiffly, without really getting its feet under it.
- **Feet aren't locked to the ground** while walking, so they may slide. The animation hasn't been judged in motion with a second player.
- **A load launched off a crew member** can still set off a second launch when it's put back (caught the same way, see the log).
- **Tool animation not judged:** taking a tool out and putting it away hasn't had the owner's verdict on speed. Grabbing something with a tool out
  still hides the tool at once.
- **The tool bar has 3 slots,** so a fourth tool wouldn't show (that's how the export bug hid Straps). Blackwater has 2.
- **Other seeds:** the default seed is clean, but seeds 2, 5 and 8 each fail a check that depends on chance (see "Blockers / risks").

## Log, newest first

Done 2026-11-05, more playtest feedback:
- **A motor on the hoist collapsed the corridor without touching it** ("you could even see it swinging"). The deck counts everything
  inside a box reaching 2.2 m above it, so a load hanging there counted as weight on it. Now nothing hanging from a hoist counts,
  nor cargo strapped to a hoisted trolley (`DamagedCorridor.counts_as_load`). A load that really hits the deck still costs it, as
  an impact.
- **Breathing sounds removed altogether** (both loops and voice chat dipping them). "Badly hurt" stays as a state, for the shaky hands.
  The sound files are still in `audio/sfx/` and the build script, unused.
- **The blur starts at 10% health** (`faint_from`, from 35%).
- **Drowning slower:** 5 a second instead of 10, so 20 s of air from full health.

Done 2026-11-05, the owner's ask: **hands on the valve wheel** while you crank it by hand (opening or shutting). Both hands grip
the rim either side of its top, palms on its front, fingers over the edge, and go round with it as it turns; after about 60° a
hand lets go, reaches back lifted off the rim and grips again, the two half a stroke apart so they never let go together.
Replicated (`CrewMember.crank_path`), so other players see your body do it. A tool you had out goes away meanwhile. Tuning: the
"Cranking a valve" group on `Hands`. Checked in tests and stills; stills can't judge the motion. With the wrench on a valve, the
wrench's own working motion plays instead (unchanged).

Done 2026-11-05, from the owner's playtest with three friends (four players):
- **The water closes by hand:** hold LMB on a valve wheel with no tool out (RMB opens it), at the same speed as the wrench. The
  wrench still works. (`CrewMember._crank_by_hand`, host side `_host_crank`.)
- **Voices carry further:** "while still seeing my crewmates I was not able to hear them". Range 30 m to 80 m, and louder at a
  distance (`unit_size` 4 to 9) on `Head/Voice/Speaker`. Not heard by Claude; the owner judges in the next session.
- **The trolley:** "A/D should move left and right (like when taking steps), and steering should happen through the mouse."
  Steering by A/D is gone (`steer_speed` with it); the mouse turns you and it turns with you. A/D step sideways: once you're more
  than `side_dead_zone` (0.12 m) out of line, the trolley is pulled across toward you, up to `side_force` (600 N, separate from the
  push so it never weakens one), against the fixed wheels' grip: an empty trolley comes about 1 m in a second's step, the loaded
  one barely moves. Within the dead zone nothing pulls sideways, which kept the tunnel ramp climb as it was: an earlier version
  that pulled sideways all the time (sharing the push's strength) left two pushers stuck on the ramp.
- **A jack extends anywhere:** stood upright anywhere, [E] runs its ram up to what's above it (up to `max_reach`, 3 m). Only on a
  jack point does it hold a deck up; elsewhere the ram has no collision, so it braces nothing (it doesn't push or lift things).

Done 2026-11-05, the owner's ask: **a settings menu** "with all the things a normal game would have", from the main menu and the
pause menu. Controls (every action, a key and a second key: click and press to rebind, right-click to clear, conflicts swap,
reset), mouse (sensitivity, invert), video (window mode, VSync, frame rate cap, field of view), audio (volume; voice chat volume,
on a new Voice bus; microphone and push to talk, moved from the pause menu). Saved as it changes. Prompts and hints name the bound
keys, not the defaults. Checked by tests and stills of each tab; nobody has used it in play yet. Not there: a key for each
setting's description, gamepad support, graphics quality presets.

Done 2026-11-05, the owner's report: holding a pressure transmitter felt weird, it should rest on your hand. A one-handed item was held
with the palm pressed flat on the side facing you, fingers up. Now the hand goes under it, palm up, fingers forward: it rests on your
palm (`Hands._find_grips`, one-hand branch). The carry spot came up a little (`one_hand_spot` y -0.25 to -0.16, out to 0.6 m) so you see
your forearm under it; your palm itself is hidden by the item from your eyes, as it would be. Checked in stills from your eyes and
from outside. The test that checks it had put the player behind the sensor's wall, falling out of the world; it stands in front now.

Done 2026-11-05, three from the owner after playing 2.0:
- **"Only 6 of 8 pressure transmitters":** there are 6; the other 2 bonus items are the spare-part crates. The HUD lumped them as
  "salvage 0/8", so it now counts by kind ("sensors 0/6 · crates 0/2"; `SalvageContract.bonus_kinds`).
- **Hoist 2's A and D were the wrong way round** for whoever stands at its controls (they face the rail from the other side from
  hall 1's). `OverheadHoist.flip_controls` swaps them, set on hoist 2 only, so hall 1 is unchanged.
- **Stamina was too punishing: health instead.** Effort is free now (sprinting, jumping, carrying, pushing, tools). Health (100):
  hits hurt as before (`hit_damage`), falls hurt (over 7 m/s, about a 2.5 m drop: 6 m costs about 46; landing in water at least
  0.8 m deep doesn't), and water over your head (10 s of air). It heals 3 a second, 6 s after you were last hurt. Zero: you pass
  out as before. Heavy breathing and the blur now come from being badly hurt (below 30%), getting your breath back from healing.
  A health bar is always on screen. **Everyone hears a hit sound** when someone gets hurt by 3 or more, from where they are
  (`HurtSound`, from the replicated `Vitals.hurts`; checked over the network too). The sound is the owner's pick, by ear, after
  turning down punches and synthesised hitmarker ticks: a dull thud (rubberduck "100 CC0 SFX" hit_01, cut to 0.12 s and 6 dB down on
  `HurtSound` after a first listen), one sound,
  no variations. `tools/build_sfx.py` also has `synth_tick` and `synth_thud` now, from those rounds. Claude's
  numbers, not played yet; drowning stayed although the owner only named hits and falls.

Done 2026-11-05, from playtest feedback ("the level felt shallow"): **Blackwater Station 2.0**, a second mission. An east wing:
pump hall 2 with motor 2 on a mezzanine and a second hoist that lowers it to trolley 2; a flooded bridge to the bay (a second
damaged deck, jack point in the channel below); a switchgear basement at pit level with VFD 3, joined to the tunnel annex; VFD 2
on a platform in the control room; two more sensors, two 90 kg spare-part crates, a third jack, a second deposit zone, 20 minutes (later back to 15, the owner's call).
The owner approved the plan first. Built only from existing parts; the one code change is that `SalvageContract`'s text and rules
are settings now (how many contract items, their names, more deposit zones, more damaged decks), defaulting to Blackwater's.
The first stair onto the mezzanine started against a wall, so you could only step onto its side, which you can't: the test bot
slipped under it. It now starts on open floor.

Done 2026-11-05, the owner's ask: **idle motion for tools, and a strap end that isn't stiff.** A tool you hold breathes with you (a slow
sway of about 3 mm) and bobs with your steps when you walk (about 20 mm at full speed), keeping time with distance walked. Low on
stamina, breathing hard, the sway grows to three times and quickens: tired hands aren't steady. Working the tool takes over from it.
The straps' hook now hangs from the ratchet on a short length of webbing (`Dangle`, a reusable node: put loose parts under it): it lags
when you move or turn, swings past, and settles in about a second. Tuning: the "Holding a tool" group on `Hands`, and the `Hook`
node under `StrapsModel`. Not played yet; stills can't judge motion.

Done 2026-11-05, the owner's report: your hand went through walls. Your own tool and hand are drawn, not simulated, so close to a wall or a
prop they went into it. Now they draw back and down as far as needed (rays from your eyes to the tool's tip and your hand, each physics step,
trying a few depths), the tool's head tipping up; right up against a wall the tool drops out of view, as you'd lower it. Straight back
looked wrong in stills: it loomed huge at your face. Tuning: the "Against walls" group on `Hands`. Not covered: things you carry and the
trolley bar are physical, so hands on them stop at walls already; other players' view of your body isn't checked. Not played yet. The owner
said the bolt sounds are enough for the wrench (no new sound).

Done 2026-11-05, the owner's ask: **tools move while you work them.** Holding the button on something (`CrewMember.working`, replicated, so
everyone sees it): the wrench's handle swings back and forth around its head, the bolt, 1.4 strokes a second, your hand and arm going with it;
the straps' ratchet lever pumps and the roll rocks, 2.2 a second. It eases in and out, and ends when the host ends the hold (the bolt's out,
the wrench slipped). Tuning: the "Working it" group on each tool (`Tools/Wrench`, `Tools/Straps`). Checked in tests and stills; stills can't
judge motion, and **the owner hasn't seen it yet**. No sound added for the motion (the straps already ratchet; the owner picks sounds by ear).
Also: a voice now ends 0.3 s after its last packet even if its speaker stalled (a test caught a voice that never ended headless).

Done 2026-11-05, the owner's ask: **proximity chat** (`CrewVoice`, `Head/Voice` on the player). Choices Claude made, from the plan:
- No plugin: 16 kHz, 8 bits a sample (mu-law, as phone lines), about 128 kbit/s per person talking, through the host. Fine on Tailscale.
- An open mic with a noise gate by default; "Push to talk [V]" in the pause menu switches to holding V (V also opens an open mic at once).
  The pause menu also picks the microphone: the owner's PC has 17 input devices, and the game otherwise takes Windows' default. Both are saved
  in `user://settings.cfg`.
- Voices come from the speaker's head and fade with distance (30 m at most). A wall between you takes the highs off (about 1 kHz left, and
  quieter), water over either of you more so; passing out silences you. Your own breathing dips while someone near you talks, and teammates'
  breathing carries only 7 m.
- About 80 ms of buffering against a bumpy connection, and no echo cancellation: **players should wear headphones**, or the gate opens on
  the other players' voices from your speakers.
Checked: the real microphone reads through the muted Mic bus on the owner's PC (windowed run; nobody spoke, so nothing was sent), the tests
(encoding, the gate, a voice playing, the wall, passing out, breathing), and a client's voice reaching the host over ENet. **Not heard:** Claude
can't listen; the owner and their friends judge how it sounds.

Done 2026-11-05, from the playtest: lifting something together, your arms stretched far too long ("goofy"; the owner wanted it limited, not
gone). Your own first-person arms can now stretch to 1.2 m from the shoulder, down from 1.5 (`Hands.arm_reach`); past that, the hand stops short.
And, the owner's choice from Claude's suggestion: **sharing a load, you lose your grip if it's out of reach** for more than 0.4 s (`grip_reach`
1.4 m out from your body, at any height; `overreach_time`), with 1 s to step in after taking hold (`take_hold_time`). So lifting together
needs you to stand close and move together. The tests' lifters had stood 1.6 m from the rubble, which now counts as too far: they stand a step
away. **Not played yet:** the numbers are Claude's guesses, for the owner and their friends to judge.

Done 2026-11-05, the owner's follow-up: your hands on the trolley blurred while steering (the trolley itself didn't). Two causes, both from physics
running at 60 steps on a 240 Hz screen: the hands were aimed at where physics last had the bar, and A/D steering turned you inside the physics
step. Measured with a windowed probe pushing and steering: before, your palm slipped up to 7 px against the bar each frame and the view turned
0, 0, 0, 1.17 degrees; after, at most 0.3 px, and an even 0.29 degrees every frame. The fix applies to carried items too.
Then, from the owner: smooth slowly, but with a quick mouse turn the arms still blurred while pushing. The first fix moved the finished hand
pose by however far the trolley's drawn position lagged physics, which turned the view-based offsets twice: the palm went up 1 px a frame
and then snapped back 3 on each physics step. Now the grip is worked out from the drawn trolley from the start. Measured at 3 rad/s: the palm
moves exactly with the bar every frame (jerk p90 4.9 px, now 0.65). Not played yet.

Done 2026-11-05, the owner's report: things blur when you keep them in view while moving. Physics runs at 60 steps a second and the owner's screen
draws 240 frames, so positions moved every fourth frame while mouse look moved every frame. Now the world is drawn between physics steps and your view
is placed every drawn frame. Measured with a windowed probe walking sideways while turning steadily: before, the post moved 3, 3, 3, 14 px; after, about
5.7 px every frame. To make that work, your own arms and tool now ride the camera (`Head/Camera3D/ToolModel`, `ArmL`, `ArmR`), and the aim rays moved to
`Head` (they still shake with the view). Checked in a still that your hand still sits on the wrench.

2026-11-04, the first real two-player test over the internet, reported by the owner: no disagreements between what each player saw; the tool crash and
the reactor in the menu (next entry); the trolley feels weird for players, not looked at yet ("Pick up here").

Done 2026-11-04, from the owner's first real two-player test (their words: no disagreements between what each player saw):
- **Every exported game had all the tools, and crashed whoever it played with** (the owner ran the editor, their friend the `.exe`). Godot's export
  was dropping lists set in scenes, so the level's tool list came out empty, which means "all of them". The friend's tool number then went past
  the end of the owner's two tools. Fixed at the cause (see "Exports keep scenes as text" in `ARCHITECTURE.md`), and a tool number a machine
  doesn't have no longer crashes it. Measured in a real export, on a host and a client.
- **That export bug also emptied the menu's mission list and each tool's `handles`,** so a friend on the `.exe` never got "switch to" hints.
- **The Flooded Reactor is gone,** as the owner asked, with what only it used: the winch and pressure tools, the gate, cables, bollards, supports and
  braces, the extraction lever and lift, the pressure network, the drain pump's old script, the HUD's pressure bar, and its two tests (`smoke_test`,
  `net_test`). The mission dropdown stays, with one entry, for new levels. `git log` has it all (last there: `a6deadb`). Sound files only it used are still in `audio/`.

Done 2026-11-04, the owner's ask: the mirror at the bay entrance is gone, since they don't need it any more. The component stays
(`scenes/components/mirror.tscn`) as they asked earlier, and no level uses it: drop it into a level to look at your own body again. Its
test brings its own copy.

Done 2026-11-04, the owner's ask: taking out and putting away a tool is animated, so it's "not so rough". **Not played yet: the owner
judges the speed.** In first person the tool swings up from below the screen with your hand on it, and goes back down the same way;
changing tools, the old one goes down before the new one comes up; changing your mind halfway turns it back without a jump. Other
players see the hand go to the tool belt and bring it up. It only looks: the tool works from the moment you press the key, so nothing
got slower to use. Letting go of something brings your tool back up the same way. **Grabbing something with a tool out still hides
it at once,** because the hand is already on what you grabbed. Tuning: the "Taking a tool out" group on `Hands`. No sound yet: the
owner would pick one by ear. Checked in stills (the first frames and settled) and by tests; stills can't judge the motion.

Done 2026-11-03, the owner's ask: the wrench and straps look like what they are. `Head/ToolModel` holds a `WrenchModel` and a
`StrapsModel` made of primitive meshes (edit them in `scenes/player/player.tscn`); `CrewTool.model` picks one, and tools without
one (the reactor's winch and pressure tool) still show the coloured `Box`. Checked in screenshots.

Done 2026-11-03, the owner's ask: your first-person hand is the one others see. `scenes/player/crew_hand.tscn` is one shared scene
used by the body and by `Head/ArmL`, `ArmR`, with the same sleeve and forearm, so change it once. Two-handed grips moved back from
the item's near corners, where the gloves filled the screen.

Done 2026-11-03, the owner's pick (option A of three): **a limp ragdoll when you pass out** (`scenes/player/crew_ragdoll.tscn`,
`CrewRagdoll`). 11 light physics parts (under 8 kg) joined at the body's joints; the pivots follow them while down, then blend back up
over `rise_time`. Only for show: each peer simulates its own and nothing is sent, so bodies can land slightly differently, and the real
capsule, reviving and blocking don't change. On collision layer 6, which nothing else looks at, so it's no corridor load or trolley cargo.
Options B (limp from big hits, then recover) and C (physics-driven body all the time) are not built.
Fixed after the owner saw it: the head stayed down after getting up, depending on how it landed (`CrewBody` now restores every joint).

Done 2026-11-03, the owner's ask: palms touch what they hold. `Hands._find_grips` rays each physics step against the item's collision
shapes and keeps the spot in the item's space; `_palm_on` lays the hand flat on it (`Hands`, and `CrewBody` through `reach`'s `hand`).
On the sides of a two-handed item, on the side facing you of a one-handed one, palms down on the trolley bar.
**Hands rebuilt after the owner saw them backwards** (the thumb was on the wrong side for the palm): real proportions, four fingers of three joints, a thumb that swings across the palm, palms toward the legs when hanging. Still weak: the first-person wrench grip, where the hand shows nearly edge-on (tuning: `Hands.TOOL_FINGERS`, `TOOL_HAND_BACK`, `Head/ToolModel` and `Head/ArmR` in the player scene). **Fingers curl** (`CrewHand`): feeling for the surface at the fingertips (`Hands._curl_around`),
nearly flat on a box, following a round shaft, hooked over an edge; wrapped on the bar; a fist on a tool, fingers under the handle and thumb on
top (`CrewTool.grip_radius`, `Hands.TOOL_FINGERS`). Relaxed when empty. Same on the body.
Items are now held as far out as they're deep from where you stand, not by their longest side, so a tall thin one comes in within an
arm's reach. Dragged, shared or very long items: the arm still stops at its reach, so a hand can fall short.

Done 2026-11-03: a mirror (`scenes/components/mirror.tscn`, `Mirror`), to check the animations. The instance at `Bay/Mirror` has
since been removed; the component stays. Your first-person arms and tool are hidden from
it (`CrewMember.FIRST_PERSON_LAYER`), so your tool doesn't show in the mirror's hand; another player's does.

Done 2026-11-03, the first player model, from notebook sketches by the owner's girlfriend, who designed the players (`scenes/player/crew_body.tscn`, `CrewBody`): work boots,
tool belt, collared vest, long thin limbs, fingerless gloves, oval head with wraparound goggles, hard hat with
peak, ridge and lamp. (The sketch's breathing valve and the chin strap were removed at the owner's request: only goggles on the face.) Primitive meshes on Node3D pivots at every joint, ready to animate. Only the vest takes the crew
colour. Fixed on the way: **nobody could see anyone else's body**, because all bodies sat on the layer every camera hides; now only
your own does. Other players' arms are the body's own. Skin tone is a placeholder.
**Animated** (`CrewBody.animate`, procedural, from the replicated position and state, so nothing extra is sent): legs and arms swing
to the real speed at the Footsteps' pace, walking or running, with lean and hip bob; legs tuck in the air; arms out and slow legs
wading, a slow kick treading water; arms reach for what's held with elbows bending. Passing out is the ragdoll now (above).
Tuning: the exports on the `Body` node. Not seen with a real second player; solo, you can't see it without a second copy of the game or a `Mirror` dropped into the level.

Done 2026-11-03, the owner's ask: tools only show when taken out. You start with empty hands (`CrewMember.tool_out`, replicated).
A tool's number takes it out and again puts it away; the scroll wheel takes one out and cycles. With no tool out there's no tool
prompt: aiming at a bolt says which number to press. Carrying still hides it, and it comes back when you let go.

Done 2026-11-03, over a real connection (`tests/blackwater_net_test.gd`, localhost only): carrying, shared lifting and reviving
all agree between host and client. It found that a client's carried item trailed its hands by 0.6 m walking or turning, since its
position comes from the host. A client now draws its own held item at its hands (`Prop.local_hold`), unless the host has it more
than `HELD_DRIFT` (1.5 m) away, as when a wall holds it back. Not tested: that wall case, and how it looks on a real connection.

Done 2026-11-03, the real cause of the motor turning up in odd places after a collapse: **a load forced into a crew member gets
shot out of them.** Crew can't be pushed, so the motor pressed between the floor and a player was thrown at 285 m/s (it landed
370 m away, fell off the map, and reset to its start). About one Blackwater run in ten did this once a test put a player in the
pile; the "launched at" warning caught it touching `VoidFloor` and the player. Now `Prop._undo_launch` (above `max_speed`, 30 m/s)
puts it back where it last was and lets it through that crew member until they're clear, and a launch no longer counts as a hit
on them. That last part is probably what threw players when the end slabs dropped. The off-map fix stays as well.
Left: someone standing on the launched thing can shift a few metres in its one runaway step. Not verified in play: whether a
load settling through a passed-out player looks right.

Done 2026-11-03, polish for the game test:
- **Breathing, one sound at a time:** exerting yourself below 30% stamina, heavy breathing, heaviest at zero. Resting below
  60%, you get your breath back, fading out as stamina returns (`Vitals.heavy_below`, `recover_below`). Silent underwater and
  passed out. Replicated, so nearby players hear it. The owner played it: transitions, volumes and the blur are ok. A third,
  quiet "strain" layer from 60% was tried and removed at their suggestion.
- **Why volume changes did nothing:** a 3D sound at zero distance from the listener goes to its maximum whatever its volume
  (measured: -9 and -40 dB came out the same). Your own breathing is now a plain sound; other players' stays 3D. Anything else
  placed at the camera would have the same problem.
- **Sounds:** the owner's picks, cut from one CC0 recording (Freesound 33939) so it's one voice, low-cut at 250 Hz for a car
  behind it; both at -10 dB. Synthetic breaths were tried and not picked; `synth_breaths` in `tools/build_sfx.py` stays for
  the listening page.
- **Fainting blur:** below 35% stamina (`faint_from` on the HUD) the world blurs as the edges darken, drifting a little near
  the end; HUD text stays sharp (`shaders/faint_blur.gdshader`). Checked in screenshots at 30%, 15% and 3%.
- **End slabs no longer fling you** (`Prop._on_body_entered`): a prop dropping away under your feet isn't a hit. Test: stand
  on an end slab when the corridor goes, and you ride it down.
- **HUD:** the tool bar fades after 4 s untouched (`tool_bar_hold`) and comes back when you change tool or your hands fill
  or empty. Removed the "Holding it free" toast, which the prompt already says. The feed needed no trimming: it only carries
  real events (joins, the truck or lift called, a burst main, salvage secured).
- **Arms:** hands now sit on the visible trolley bar (`Trolley.grip_for`), and on the near side of a sensor. Checked in
  screenshots, along with the sensor in the right hand.

Done 2026-11-03, the owner's design (see what you carry in your hands; size decides one hand or two; hands full, no tools):
- What you carry alone now sits in your hands and moves with you (`Hands._hand_spot`, tighter spring, follows the hands'
  own movement and your turning). Dragged or shared loads stay at arm's length as before. It's still a physics body.
- **One hand or two by size:** longest side of the collision shapes over `one_hand_size` (0.35 m), or too heavy to lift
  alone, takes both. In Blackwater only the sensors fit one hand (the right).
- **Carrying anything blocks tools** (the owner's call, after trying a sensor in one hand with a tool in the other): the
  tool is put away, you can't use or change tools, the slots dim. The host refuses a tool hold too.
- **Throw moved from LMB to RMB** (LMB does nothing while you carry).
- **Visible arms:** Head/ArmL and ArmR, on every peer via the replicated `Hands.held_path`. They also take the trolley handle.
- Turned upright with [R] in your hands, it stays vertical and turns with you too (the owner's call): it looks the same from
  your view. Free already did; Flat is unchanged. Dragged or shared, it only stays vertical.
- Looking down reaches out to `set_down_reach`, so setting something down gently still works. Salvage labels hide while
  held. Checked in screenshots: sensor, VFD module, jack, trolley handle, and a test teammate's arms.

Done 2026-11-03, the owner's design (one stamina bar, no HP; lifting together; "press R to revive" solo):
- **Stamina** (`Vitals`) replaces breath. It pays for sprinting (11 s of it), jumps, swimming, working a tool, and real
  effort: what you carry as a share of what everyone on it can lift, the force your hands put on the trolley. Efforts under
  40% of your strength are free. A hit costs 0.1 per kg·m/s. Underwater it drains 10/s and doesn't come back (10 s of air
  when fresh, less when tired). Measured: a pair pushing the motor up the tunnel ramp use about 60 of 100 each.
- **At zero you pass out, whatever took it there** (the owner's call, 2026-11-03: stamina is the health bar, as in
  LOCKDOWN Protocol; an "arms give out first" stage was tried and removed). Sprinting flat out empties it in 11 s, dragging in 9 s,
  pushing at full force in 16 s, carrying the VFD alone in 21 s. The owner says the numbers feel right. "Flattened by a huge hit" stays.
- **Passed out:** you stay where you fell. Teammates aim at you and press [E]. Alone in the mission, [R]. By yourself you
  come round after 30 s, except underwater, where you respawn at the start after 30 s (Claude's suggestion; the owner: "leave
  it like that for now"). This replaces the old 5 s respawn.
- **Lifting together** (`Hands`): lifting strength adds up, 58 kg each, tracked by `Prop.carriers` (replicated). Two lift
  60 kg of rubble; four manage 232 kg, so a 180 kg beam but never the 450 kg motor. If a teammate lets go and you can't
  hold it alone, it comes down. Only a load you can lift alone can be thrown.
- **HUD:** a small stamina bar only when not full (red under 25%), the view closes in when nearly out, the screen goes
  dark when you pass out. The breath bar is gone, and the controls line moved to the pause menu.
- Tests keep the player topped up (`fresh`) outside the ramp and stamina sections, so older checks aren't about being tired.

Done 2026-11-03, from the owner's bug report (after a corridor collapse with the motor strapped on, it turned up across
the corridor or in the corner of the flooding room): **falling off the map no longer flings a strapped load.** The reset
(`Prop._fell_off_map`, y < -20) moved one body while the strap joint still held the other, and the joint snapped them
together through the walls: forcing it, the motor dragged the trolley ~20 m to the pit's east end, and the trolley flew
through the corridor walls. Now the reset undoes the straps first, so each goes back to its own start or stays put.
Landing back there no longer counts as an impact.
Why they fell off the map at all was found later: the launch bug, above. The owner confirmed this fix in play ("worked as expected"). The
reset prints a `push_warning` with the name and position.

The owner's verdicts, 2026-11-03: the hoist unhook, the trolley's feel (sliding cargo, losing the handle, righting it,
the runaway pull) and the debris rules all "feel ok". Hooking strapped cargo lifting the whole trolley is right ("as it'd
be in real life"). All of it was played solo.

Done 2026-10-29, the owner's call: **anyone who can reach the hook can unhook it**, even while the load hangs (it
drops; the fall costs condition as usual). The old "rest it on something first" rule (`unhook_share`) is gone.
Test: the hoist lifts the empty trolley by its deck lug, a teammate beside it unhooks it in mid-air, and it drops.
The owner confirmed the straps work in play.

Done 2026-10-29, ratchet straps (the owner's design: a tool, 1 s, the hoist can lift strapped cargo, straps visible):
- The STRAPS tool ([2] in Blackwater, next to the wrench; `strap_tool.gd`). Hold LMB on the trolley, its handle or its
  load for `Trolley.strap_time` (1 s; two crew halve it): everything resting on the deck is strapped down. Again to undo.
  The wrench's ratchet loop plays while ratcheting (`StrapSound`).
- Strapped cargo never slides, stays on if the trolley tips, and a hoist (or hands) moving it moves the trolley with it.
  "The hoist can lift strapped cargo" means lifting the whole trolley+load: the owner confirmed it, 2026-11-03.
- Visible straps: two blue ribbons pulled tight over the load's collision shapes (rays + convex hull), on every peer.
  Checked in a screenshot: they hug the round motor from deck edge to deck edge.
- Fixed on the way: clients couldn't see the trolley's load (their props are frozen copies), so remote pushers always
  walked at the empty-trolley speed. The load mass is replicated now.
- Not covered by a test (still): a client seeing straps go on (the net test runs the replication with nothing strapped), and a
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
- The owner played this and said it feels ok, so one person righting it, 0.7 m and 45° stand. A loaded trolley that tips loses its
  cargo; the motor then has to be hoisted back on.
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

Tests, all passing on `main`:
- `tests/blackwater_test.gd`: 365 checks.
- `tests/blackwater_net_test.gd`: host and client agree, over localhost ENet (including how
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
  - cargo sticks to the deck, until something breaks it loose; straps hold it for good
  - `push_torque` 1400 (`deck_friction` was 0.85 here; on 2026-10-29 it became 0.36 static / 0.25 sliding)
  - additions the owner asked for (2026-10-29): you lose the handle over a ledge or when it tips, you can right it
    by hand, and a runaway pulls you after it
  - it must not copy R.E.P.O.'s cart
- Collision shapes match the meshes (motor, trolley handle, support jack).
- Blackwater is meant for a group: hard solo (hooking needs someone at the hook, the tunnel ramp needs two pushers) is
  accepted.
- The corridor's warnings and `overload_rate` 18 (~3.5 s to back off with a loaded trolley): the owner said "better".
- Health, not stamina (changed 2026-11-05: the owner found stamina too punishing). Hits, falls and drowning hurt; effort is free;
  it heals slowly. At zero you pass out, whatever took it there. The stamina entries in the log below are history.
- Carrying anything blocks tools, even a one-handed item. Size only decides one hand or two. Throw is RMB; LMB is the tool.
- You start empty-handed: a tool's number takes it out and puts it away.
- Upright with [R] in your hands turns with you. Hooking strapped cargo lifts the whole trolley ("as it'd be in real life").
- Underwater and passed out: you respawn at the start after 30 s unless someone reaches you ("leave it like that for now"). Solo: [R].
- Only the goggles on the face. The body's design is the owner's girlfriend's: her sketches are the reference
  (`C:\Users\XPC\Downloads\WhatsApp Image 2026-11-03 at 3.33.14 PM.jpeg`).
- Ragdoll is option A: limp only when passed out, cosmetic and local to each peer. Not a physics-driven body (it would risk the
  approved movement, and it's a different game feel).
- Blackwater's layout is for testing: don't chase edge cases specific to it. Bugs in the reusable systems still matter.
- Sound: real recordings, not synthesised (the owner found the synth "lo-fi").
- Sound picks made by ear on the listening page (`tools/audition_sfx.py`, picks in
  `UNSTABLE_sound_packs/_audition/picks.json`). Kept as they were: concrete impacts, brake clunk, tremor, truck engine
  (quieter), trolley rolling (higher, much quieter), hum / room tone / pit water (much quieter), drips (quieter).

## Blockers / risks
- No hard blockers.
- Never tested on two real machines or with 3–4 players (localhost only). Remote-player smoothing is untested.
- A careful hoist can still knock the motor's condition in some seeds (41% vs 44% lost on 2026-10-29). Look at it when tuning the hoist.
- **Blackwater's test runs one fixed seed, with no random tremors** (fixed 2026-11-03). The flaky "sudden jolt" check: the tremor that
  starts each phase ignored `_quiet()` and fired at clock 135 s, kicking the motor in a random direction toward the handle, which stops
  its slide at about -0.15 m. `_quiet()` now stops phase tremors too, and the motor is re-seated before the jolt. A failure on the
  default seed now means something changed, so don't rerun it away.
  Other seeds find rare physics such as the launch bug: `-- --seed=N`, worth a few after physics changes. Of seeds 1-10, seven pass. Still
  depending on chance there: seed 2 "it cracks" (warning cracks are chance within the window), seed 5 "careful hoisting" (38% lost), seed 8
  "standing on a slab when it goes" (the motor can land on you, fair in play; the next check, the corridor hoist's prompt, fails with it).
- Most sounds were chosen by ear on the listening page and not yet judged in the game's mix. The breathing sounds were judged in play.
- The crew's body, ragdoll and arms have only been seen with simulated teammates. Each peer's ragdoll lands differently by design.

## Next steps (owner's call on order)
1. **Debris and trolley feel: the owner says they feel ok (2026-11-03).** If that changes, the tuning is
   `lose_grip_momentum`, `foot_grip`, `body_mass` on the crew; `fragility` / `damage_threshold` on each salvage;
   `release_height`, `tip_angle`, `push_force` on the trolley.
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
   Not covered yet: the swing door.
3. **Network readiness** (recommended next, see "Start here"): a lag/packet-loss test, and a player disconnecting mid-run.
4. Playtest Blackwater (ideally online) and tune from feel:
   - the new layout: hoisting from the booth, the tunnel route's difficulty (debris, ramp, flooding)
   - hoist braking and swing
   - corridor tolerance
   - fragility and damage thresholds
   - flood rates
5. An emergency drain pump (the spec's other deferred tool; ratchet straps are done). The reactor's `drain_pump.gd` was removed with it, and ran off its pressure network, so this starts fresh.
6. Low-poly art and a lighting pass.
7. **Make new levels easier (the owner's call, 2026-11-03: after the other goals).** A throwaway level of only the 8 required
   nodes plus unwired parts ran a full solo mission with no errors, but only the crate was actually used. To do:
   - a `level_template.tscn` with the required nodes and their 4 signal connections already wired;
   - `SalvageContract` text from each item's name instead of the hard-coded "sensors", "VFD power module", "pump motor";
   - `WinchTool` guards a missing `Toolkit` (`crew.mission.toolkit` is used unguarded: read in the code, not run);
   - the off-map limit (y < -20 in `Prop` and `CrewMember`) becomes an editable value.

## Sources
- Player design: the owner's girlfriend's notebook sketches (path under "Recently settled").
- GDD v0.1: `C:\Users\XPC\Downloads\UNSTABLE_Game_Design_Document.pdf`.
- Codecks backlog pack: `C:\Users\XPC\Downloads\UNSTABLE_Codecks_Import_Pack\`.
- Blackwater Station spec: the owner's ChatGPT conversation
  `https://chatgpt.com/share/6ad802e0-2b30-83e8-8fbd-deff1d1689fe`. WebFetch only shows the page title. Download the
  HTML and JSON-decode the `enqueue("…")` stream to read it.
