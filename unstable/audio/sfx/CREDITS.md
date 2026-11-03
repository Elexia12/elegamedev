# Sound credits

Every recording here is **CC0** (public domain): free to use, modify and ship, no attribution required. Credited anyway.
`tools/build_sfx.py` turns the packs below into these files (trimmed, loudness-matched, loops crossfaded).

| Pack | Author | Link | Used for |
|---|---|---|---|
| Impact Sounds | Kenney | https://kenney.nl/assets/impact-sounds | metal (medium), tin, plank impacts; the brake's and the jack's plate clunks; footsteps |
| RPG Audio | Kenney | https://kenney.nl/assets/rpg-audio | metal latch (the brake, the wrench and jack ratchets, the jack's release) |
| Sci-fi Sounds | Kenney | https://kenney.nl/assets/sci-fi-sounds | low engine (truck) |
| 75 CC0 breaking / falling / hit sfx | rubberduck | https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx | concrete hits, cracks, damage crunch, collapse, grit |
| 100 CC0 SFX | rubberduck | https://opengameart.org/content/100-cc0-sfx | the pipe burst's slam; the jack's release spring |
| 100 CC0 SFX #2 | rubberduck | https://opengameart.org/content/100-cc0-sfx-2 | hall hum, the bolt coming free |
| 30 CC0 SFX loops | rubberduck | https://opengameart.org/content/30-cc0-sfx-loops | hoist motor, trolley rolling, spray, control-room tone |
| 40 CC0 water / splash / slime SFX | rubberduck | https://opengameart.org/content/40-cc0-water-splash-slime-sfx | pit water, inlet water; splashing and wading footsteps |
| Steam release sounds | (OpenGameArt, CC0) | https://opengameart.org/content/steam-release-sounds | the burst pipe's hiss and spray |
| Tree Creaking | (OpenGameArt, CC0) | https://opengameart.org/content/tree-creaking | the deck creaking under load |
| Dripping water loop | (OpenGameArt, CC0) | https://opengameart.org/content/dripping-water-loop | tunnel drips |
| rumble fx | (OpenGameArt, CC0) | https://opengameart.org/content/rumble-fx | tremors |
| Big Metal Chain | qubodup (Freesound) | https://freesound.org/s/199282/ | hoist chain |
| Stone Crumble 2 | Kastenfrosch (Freesound) | https://freesound.org/s/521956/ | the deck settling under weight |
| Breathing | scarbelly25 (Freesound) | https://freesound.org/s/33939/ | a crew member's strain as stamina drops |
| heavy breathing while running | florianreichelt (Freesound) | https://freesound.org/s/456037/ | a crew member's heavy breathing, close to passing out |

`breath_recover_loop` is synthesised (`synth_breaths` in `tools/build_sfx.py`), not a recording.

To swap a sound: replace its `.wav` (same name), or change the source in `tools/build_sfx.py` and rebuild.

## Rebuilding: where `tools/build_sfx.py` expects the packs
They are already downloaded and unzipped on the owner's machine at `C:\Users\XPC\Documents\Godot\UNSTABLE_sound_packs\`
(outside the project, so Godot doesn't import them; the zips are in its `_zips\`). Otherwise unzip each into one folder
(`<packs>`) as below. Then `python tools/build_sfx.py <packs>`.

To choose sounds by ear: `python tools/audition_sfx.py <packs>` serves a listening page at http://localhost:8765 (the
current sound next to alternatives, per slot; `--serve` skips re-rendering). Picks save to `<packs>/_audition/picks.json`.

| Put it at | Download |
|---|---|
| `kenney_impact-sounds/` | https://kenney.nl/media/pages/assets/impact-sounds/87b4ddecda-1677589768/kenney_impact-sounds.zip |
| `kenney_rpg-audio/` | https://kenney.nl/media/pages/assets/rpg-audio/8e99002d76-1677590336/kenney_rpg-audio.zip |
| `kenney_sci-fi-sounds/` | https://kenney.nl/media/pages/assets/sci-fi-sounds/6b296f9ecf-1677589334/kenney_sci-fi-sounds.zip |
| `oga/sfx_breaking_and_falling/` | https://opengameart.org/sites/default/files/sfx_breaking_and_falling.zip |
| `oga/100-CC0-SFX_0/` | https://opengameart.org/sites/default/files/100-CC0-SFX_0.zip |
| `oga/sfx_100_v2/` | https://opengameart.org/sites/default/files/sfx_100_v2.zip |
| `oga/sfx_loops/` | https://opengameart.org/sites/default/files/sfx_loops.zip |
| `oga/water-splash-slime-sfx/` | https://opengameart.org/sites/default/files/water-splash-slime-sfx.zip |
| `oga/steam_hisses/` | https://opengameart.org/sites/default/files/steam_hisses.zip |
| `oga/tree_creak.ogg` | https://opengameart.org/sites/default/files/tree_creak.ogg |
| `oga/atmo.mp3` | https://opengameart.org/sites/default/files/atmo.mp3 |
| `oga/rumble.wav` | https://opengameart.org/sites/default/files/rumble.wav |
| `freesound/199282_big-metal-chain.mp3` | https://cdn.freesound.org/previews/199/199282_71257-hq.mp3 |
| `freesound/521956_stone-crumble.mp3` | https://cdn.freesound.org/previews/521/521956_311243-hq.mp3 |

`freesound/` also holds other CC0 chain and stone recordings that were offered but not picked (the id in each name
is its page: `https://freesound.org/s/<id>/`).

The packs hold many more sounds than are used (e.g. 11 machine loops, footsteps, splashes): good alternatives.
