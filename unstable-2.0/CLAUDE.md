# UNSTABLE 2.0 — instructions for Claude

A from-scratch, physics-first remake of `../unstable/` (1.0), in its own Godot 4.7.2 project (Jolt, GDScript, ENet).
1.0 is untouched and still runs. Don't mix the two: no shared files, different port, different save folder.

Read as needed: `PROGRESS.md` (state, open questions), `ARCHITECTURE.md` (how and why), `README.md` (how to play).

## Rules (from the owner)
- North star: *the environment is the enemy, physics is the puzzle, cooperation is the solution — until cooperation
  becomes the problem.*
- 2.0's brief: ragdoll physics, goofy art in the spirit of R.E.P.O. and PEAK, everything physical, own take on Blackwater,
  **no reactor level**.
- If something can be a force on a body, make it one. No scripted toggles, no "press E to carry".
- Minimal text on screen and in the world.
- Systems are editor-visible nodes and scenes, tuned by `@export`s with `##` comments.
- Explain changes in plain play terms. The owner judges feel by playing and picks sounds by ear.
- The player design is by the owner's girlfriend: credit her; her sketches are the reference (path in `../unstable/PROGRESS.md`).

## Commands (Git Bash)
```
bash tests/run_all.sh              # everything, about a minute; run before committing gameplay changes
"/c/Program Files/Godot/Godot.exe" --headless --path . --editor --quit-after 200     # after adding a class_name or a sound
"/c/Program Files/Godot/Godot.exe" --headless --path . -s res://tools/build_scenes.gd
```
**`tools/build_scenes.gd` overwrites** `art/*.tres`, `scenes/crew`, `scenes/items`, `scenes/ui/hud.tscn` and
`scenes/station/blackwater.tscn`. Once anyone has edited those in the Godot editor, stop using it (or delete it):
check `git log`/`git diff` on them first.

## Conventions
- Commit messages start `[+]` (new) or `[*]` (changed). Never commit `../.claude/` or `../.mcp.json`.
- Don't edit files with PowerShell (it garbles UTF-8).
- Keep `editor/export/convert_text_resources_to_binary=false`.
