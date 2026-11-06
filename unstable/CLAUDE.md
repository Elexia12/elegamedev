# UNSTABLE — instructions for Claude

Online co-op physics salvage game, Godot 4.7.2 (Jolt physics, GDScript, ENet). The owner is a solo developer.
This folder (`unstable/`) is the Godot project. The repo root also holds an unrelated project, `puddle-slide-3.0/`
(and the `editor-scenes` branch is PuddleSlide's, not UNSTABLE's).

Read first, as needed:
- `PROGRESS.md`: where things stand and what's next. Start with its "Start here" section.
- `ARCHITECTURE.md`: how the code is organised and why. Follow these decisions.
- `README.md`: how to play each mission, controls, and each level's scene tree.

## Design rules (from the owner)
- North star: *the environment is the enemy, physics is the puzzle, cooperation is the solution — until cooperation
  becomes the problem.* Judge every change against it. Problems are solved physically, not with scripted toggles.
- Keep on-screen and in-world text minimal. Instructions go in the aim prompt. Labels are short and only show up close.
- When a design spec includes a drawing, build its layout and connections faithfully. If the drawing and the text
  disagree, ask which to follow.
- Express systems as editor-visible nodes and scenes, with tuning as `@export`s (doc-commented with `##`) and reactions
  as signal connections in the scene. Don't build structure in code.
- Physics must feel smooth. Collision shapes must match the visible meshes. The trolley's feel is settled: don't make it
  copy R.E.P.O.'s cart.
- Explain player-facing behaviour in plain words. The owner checks feel by playing, so say what changed in play.
- The player design is by the owner's girlfriend: credit her, and treat her sketches as the reference (path in `PROGRESS.md`).
- Blackwater's layout is for testing: don't chase edge cases specific to it. Bugs in reusable systems still matter.

## Commands (PowerShell; the Bash tool can't run Godot's quoted path)
```
$g = "C:\Program Files\Godot\Godot.exe"
& $g --headless --path . --editor --quit-after 150      # build the class cache (needed in a fresh checkout/worktree)
& $g --headless --path . --fixed-fps 60 -s res://tests/blackwater_test.gd   # Blackwater acceptance run (365 checks, default seed; -- --seed=N for others)
& $g --headless --path . --fixed-fps 60 -s res://tests/blackwater2_test.gd  # Blackwater 2.0: its routes, salvage and contract (35 checks)
```
Network tests run two processes in real time (no `--fixed-fps`, or the host finishes before the client joins): start `-s res://tests/blackwater_net_test.gd -- --role=host` with `Start-Process`,
then the same with `--role=client`. Compare the `[host]` / `[client]` lines; they must agree. Run all three before committing gameplay changes.

An exported game can behave differently from the editor (see "Exports keep scenes as text" in `ARCHITECTURE.md`), and `-s` is ignored in an
export. To check one: temporarily add prints to `main.gd`, export to the scratchpad (`--headless --path . --export-release '"Windows Desktop"' <path>`,
with the quotes kept for `Start-Process`), run that `.exe --headless` with `-- --host` / `-- --join=127.0.0.1`, then revert the prints.

Running them from a tool call (this has bitten before):
- **Always use a time limit.** A compile error doesn't stop a `-s` test: it loops on errors forever. A Blackwater run takes about 30 s.
  `$b = Start-Process -FilePath $g -ArgumentList @(...) -PassThru -NoNewWindow -RedirectStandardOutput a.txt -RedirectStandardError b.txt`, then
  `if (-not $b.WaitForExit(120000)) { Stop-Process -Id $b.Id -Force }`, then read the files (piping Godot's output directly comes back empty).
- **If one is stuck, stop only that process.** The owner often has the editor open on this project: match `res://tests/` in the command line
  (`Get-CimInstance Win32_Process -Filter "Name='Godot.exe'"`) and never kill the editor.
- Script errors show in the stderr file: check it for `SCRIPT ERROR`, or a broken script looks like mass failures.
- New scenes or `.wav`s need the editor import above before they load. New `*_loop.wav`s also need the `.import` edit below and a second import.
- **Don't use `git stash -u`:** it sweeps up the owner's untracked `../.claude/` and `../.mcp.json`, and changed `.mcp.json`'s line endings. To
  compare with `main`, use `git stash` without `-u`, or `git worktree`.
- Long multi-line edits through a Bash heredoc can fail with an unmatched quote before anything runs: write a Python script to the
  scratchpad with Write, then run it. Scripts that edit in several steps can stop halfway: check `git status` before re-running.
- A test that passes may just be lucky: to prove a fix, first make the test fail without it, forcing the worst case if the bug depends on chance.

Sounds are CC0 recordings (Kenney, OpenGameArt; `audio/sfx/CREDITS.md`) built into `audio/sfx/` by `tools/build_sfx.py`
(needs `soundfile`; the packs are in `C:\Users\XPC\Documents\Godot\UNSTABLE_sound_packs\`, and CREDITS says how to get
them again). `tools/audition_sfx.py` serves a page for picking sounds by ear. Impacts have variations: `<slot>.tres` is an
`AudioStreamRandomizer` over `<slot>_N.wav`. `tools/make_sfx.py` still makes the old synthesised set (into `audio/synth/`).
Files named
`*_loop.wav` need `edit/loop_mode=2` in their `.import`; all of them import uncompressed (`compress/mode=0`: lossy QOA
makes noisy sounds grainy). Headless runs can't be listened to: check `playing` instead.

To check visuals, run a windowed script (`--path . --windowed -s <script>`) that saves
`get_viewport().get_texture().get_image()` to a PNG, then look at it. Set `debug_collisions_hint = true` to see
collision shapes. Delete such temporary scripts (and their `.uid`) afterwards. Name them `tests/_*.gd`, so `ls tests | grep "^_"` finds any
left behind. To see a crew body, add a teammate (`m.crew.add_member(99)`) and a Camera3D with `cull_mask = 1048573`. Stills can't judge motion:
say so when reporting animation work.

## Conventions
- GDScript with tabs, typed (`:=`), `class_name` on reusable scripts, `##` doc comments explaining the *why*.
  Match the surrounding code.
- Commit messages: `[+]` for new things, `[*]` for changes. A short subject, then a body explaining the why.
  End with the Co-Authored-By line.
- `main` is the integration branch: the owner tests from it in `C:\Users\XPC\Documents\Godot\elegamedev`. Work on a
  branch, then fast-forward `main` when the work is done and tested.
- A sound the owner will hear: they pick by ear on the listening page. Claude can't hear, so never call a sound good without them.
- Tests drive the game through `Mission.request()` (the same path player input uses). `CrewMember.bot_input` drives
  movement headless, because headless Godot can't capture the mouse. Autoloads (`Net`) aren't visible as identifiers
  in `-s` scripts: use `root.get_node("Net")`. Nor can a class script a test loads use one: game code reaches settings as
  `GameSettings.current` for that reason. Test runs don't read or write the player's `user://settings.cfg`.
- Edit `.tscn` files directly. They were first written by a throwaway generator that no longer exists.
