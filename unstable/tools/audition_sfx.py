"""A local listening page for choosing UNSTABLE's sounds by ear.

    python tools/audition_sfx.py <packs-dir>          # render, then serve
    python tools/audition_sfx.py <packs-dir> --serve  # serve what's rendered

For each sound slot it plays the current file from audio/sfx/ next to
alternatives from the packs, run through the same processing as
tools/build_sfx.py (trim, loudness, loop crossfade), so they compare fairly.
Loops are tiled so the seam can be heard. Open http://localhost:8765, pick per
slot, add notes; picks save to <packs-dir>/_audition/picks.json as you go.
Then put the picked sources into tools/build_sfx.py and rebuild.
"""
import http.server
import json
import os
import sys

import numpy as np
import soundfile as sf

sys.path.insert(0, os.path.dirname(__file__))
import build_sfx as B  # noqa: E402

PORT = 8765
SFX = os.path.join(os.path.dirname(__file__), "..", "audio", "sfx")
IMP, RPG, SCI = B.KENNEY_IMPACT, B.KENNEY_RPG, B.KENNEY_SCIFI
BFH, LOOPS, V2, WATER = B.BFH, B.LOOPS, B.V2, B.WATER
C100 = "oga/100-CC0-SFX_0/"
L = lambda rel: B.load(rel)
T = lambda rel: B.trim(B.load(rel))


pitched = B.pitched


def kset(kind, n=5):
    return lambda: [L(IMP + "%s_%03d.ogg" % (kind, i)) for i in range(n)]


def files(prefix, names):
    return lambda: [L(prefix + f) for f in names]


def scattered(paths, seconds, count, gains=(-18, -6)):
    return lambda: B.scatter([T(p) for p in paths], seconds, count, gains)


# Each slot: (name, kind, where it plays, level, loop fade, [(label, source), ...]).
# kind: "var" = random variations, "one" = one-shot, "loop" = looping.
# level: rms dB for loops / peak dB for one-shots, as build_sfx.py writes them.
# The current file (audio/sfx/) is always offered first.
SLOTS = [
    ("impact_heavy_metal", "var", "Motor, trolley, beams, swing door hitting things", -1.0, 0, [
        ("Kenney metal medium", kset("impactMetal_medium")),
        ("Kenney plate heavy", kset("impactPlate_heavy")),
        ("rubberduck metal hits", files(BFH, ["bfh1_metal_hit_%02d.ogg" % i for i in (1, 3, 4, 5, 6)])),
        ("rubberduck metal falling", files(BFH, ["bfh1_metal_falling_%02d.ogg" % i for i in (1, 2, 3, 4, 5)])),
    ]),
    ("impact_light_metal", "var", "Braces, support jack, small modules hitting things", -1.0, 0, [
        ("Kenney tin", kset("impactTin_medium")),
        ("Kenney plate light", kset("impactPlate_light")),
        ("Kenney generic light", kset("impactGeneric_light")),
        ("rubberduck metal 1-5", files(C100, ["metal_%02d.ogg" % i for i in (1, 2, 3, 4, 5)])),
    ]),
    ("impact_crate", "var", "Salvage crates hitting things", -1.0, 0, [
        ("Kenney wood heavy", kset("impactWood_heavy")),
        ("Kenney plank", kset("impactPlank_medium")),
        ("rubberduck wood hits", files(BFH, ["bfh1_wood_hit_01.ogg", "bfh1_wood_hit_02.ogg", "bfh1_wood_hit_03.ogg"])),
        ("rubberduck wood v2", files(V2, ["sfx100v2_wood_hit_%02d.ogg" % i for i in (1, 2, 3)])),
    ]),
    ("impact_concrete", "var", "Rubble and concrete slabs hitting things", -1.0, 0, [
        ("Kenney mining", kset("impactMining")),
        ("rubberduck hits", files(BFH, ["bfh1_rock_hit_01.ogg"] + ["bfh1_hit_%02d.ogg" % i for i in (1, 2, 3, 4)])),
        ("Kenney punch heavy", kset("impactPunch_heavy")),
    ]),
    ("damage_crunch", "var", "Salvage taking damage", -3.0, 0, [
        ("rubberduck metal falling", files(BFH, ["bfh1_metal_falling_01.ogg", "bfh1_metal_falling_03.ogg",
                                                 "bfh1_metal_falling_05.ogg"])),
        ("Kenney explosion crunch", files(SCI, ["explosionCrunch_%03d.ogg" % i for i in (0, 1, 2)])),
        ("rubberduck wood breaking", files(BFH, ["bfh1_wood_breaking_%02d.ogg" % i for i in (1, 2, 3)])),
        ("rubberduck misc", files(BFH, ["bfh1_misc_%02d.ogg" % i for i in (1, 2, 3)])),
    ]),
    ("crack_snap", "var", "Corridor floor cracking near its limit", -1.0, 0, [
        ("rubberduck wood breaking", files(BFH, ["bfh1_wood_breaking_%02d.ogg" % i for i in (1, 2, 3, 4)])),
        ("rubberduck hits 5-8", files(BFH, ["bfh1_hit_%02d.ogg" % i for i in (5, 6, 7, 8)])),
        ("rubberduck rock breaking 1-3", files(BFH, ["bfh1_rock_breaking_%02d.ogg" % i for i in (1, 2, 3)])),
    ]),
    ("deck_groan", "var", "Corridor floor settling as weight comes on", -1.0, 0, [
        ("creaks 1-3, no debris", files(RPG, ["creak1.ogg", "creak2.ogg", "creak3.ogg"])),
        ("creak3 + debris", lambda: [B.mix((T(RPG + "creak3.ogg"), 0, 0), (T(BFH + "bfh1_rock_falling_07.ogg"), 0.3, -9))]
         + [B.mix((T(RPG + "creak1.ogg"), 0, 0), (T(BFH + "bfh1_rock_falling_08.ogg"), 0.3, -9))]),
        ("creaks pitched down", lambda: [pitched(L(RPG + c), 0.75) for c in ("creak1.ogg", "creak2.ogg", "creak3.ogg")]),
        ("tree creak pieces", lambda: [B.section(L("oga/tree_creak.ogg"), s, 1.2) for s in (0.3, 2.4, 4.6)]),
    ]),
    ("brake_clunk", "one", "Hoist brake engaging", -1.0, 0, [
        ("plate heavy 0 + latch", lambda: B.mix((T(IMP + "impactPlate_heavy_000.ogg"), 0, 0), (T(RPG + "metalLatch.ogg"), 0.04, -8))),
        ("metal heavy 2 + latch", lambda: B.mix((T(IMP + "impactMetal_heavy_002.ogg"), 0, 0), (T(RPG + "metalLatch.ogg"), 0.04, -8))),
        ("rubberduck metal hit", lambda: L(V2 + "sfx100v2_metal_hit_01.ogg")),
        ("rubberduck slam 1", lambda: L(C100 + "slam_01.ogg")),
    ]),
    ("bolt_free", "one", "A bolt coming free under the wrench", -1.0, 0, [
        ("metal click + tin", lambda: B.mix((T(RPG + "metalClick.ogg"), 0, 0), (T(IMP + "impactTin_medium_001.ogg"), 0.1, -4))),
        ("rubberduck lock open", lambda: L(V2 + "sfx100v2_lock_open_01.ogg")),
        ("rubberduck key open", lambda: L(C100 + "key_open_01.ogg")),
        ("rubberduck tools 1", lambda: L(C100 + "tools_01.ogg")),
    ]),
    ("pipe_burst", "one", "The water main rupturing", -1.0, 0, [
        ("slam 1 + hiss 1", lambda: B.mix((T(C100 + "slam_01.ogg"), 0, 0), (T("oga/steam_hisses/steam hisses - Marker #1.wav"), 0.03, -2))),
        ("metal hit + hiss 2", lambda: B.mix((T(V2 + "sfx100v2_metal_hit_02.ogg"), 0, 0), (T("oga/steam_hisses/steam hisses - Marker #2.wav"), 0.03, -2))),
        ("explosion + hiss 4", lambda: B.mix((T(C100 + "explosion.ogg"), 0, 0), (T("oga/steam_hisses/steam hisses - Marker #4.wav"), 0.05, -4))),
    ]),
    ("collapse", "one", "The corridor giving way", -1.0, 0, [
        ("explosion 1 + falling 5 + rocks", lambda: B.mix(
            (T(SCI + "lowFrequency_explosion_001.ogg"), 0, 0), (T(BFH + "bfh1_falling_05.ogg"), 0.05, -2),
            (T(BFH + "bfh1_rock_falling_02.ogg"), 0.5, -4), (T(BFH + "bfh1_rock_falling_06.ogg"), 1.1, -7))),
        ("falling 6 + metal falling, no boom", lambda: B.mix(
            (T(BFH + "bfh1_falling_06.ogg"), 0, 0), (T(BFH + "bfh1_metal_falling_02.ogg"), 0.1, -3),
            (T(BFH + "bfh1_rock_breaking_03.ogg"), 0.3, -2), (T(BFH + "bfh1_rock_falling_09.ogg"), 1.0, -6))),
    ]),
    ("tremor_rumble", "one", "Station tremors", -1.0, 0, [
        ("rumble from 0.5 s", lambda: B.section(L("oga/rumble.wav"), 0.5, 4.0, fade=0.6)),
        ("rumble from 12 s", lambda: B.section(L("oga/rumble.wav"), 12.0, 4.0, fade=0.6)),
        ("thunder", lambda: L(V2 + "sfx100v2_thunder_01.ogg")),
    ]),
    ("hoist_motor_loop", "loop", "Overhead hoist motor while lifting/lowering (pitch rises with speed)", -10.0, 0.3, [
        ("rubberduck v2 machine 2", lambda: L(V2 + "sfx100v2_loop_machine_02.ogg")),
        ("rubberduck v2 machine 3", lambda: L(V2 + "sfx100v2_loop_machine_03.ogg")),
        ("loops machine 6", lambda: L(LOOPS + "machine_06.ogg")),
        ("loops machine 8", lambda: L(LOOPS + "machine_08.ogg")),
        ("loops machine 9", lambda: L(LOOPS + "machine_09.ogg")),
        ("loops machine 11", lambda: L(LOOPS + "machine_11.ogg")),
        ("Kenney engine circular 0", lambda: L(SCI + "engineCircular_000.ogg")),
    ]),
    ("chain_loop", "loop", "Hoist chain running through the block", -18.0, 0.3, [
        ("winch #8", lambda: L("oga/winch/winch - Marker #8.wav")),
        ("winch #9", lambda: L("oga/winch/winch - Marker #9.wav")),
        ("winch #2", lambda: L("oga/winch/winch - Marker #2.wav")),
        ("winch #6", lambda: L("oga/winch/winch - Marker #6.wav")),
        ("winch region 1", lambda: L("oga/winch/winch - Region #1.wav")),
        ("ratcheting chain (clicks)", lambda: B.scatter([T(RPG + "metalClick.ogg"), T(RPG + "beltHandle1.ogg"),
                                                         T(RPG + "beltHandle2.ogg")], 2.0, 16, (-10, -2))),
    ]),
    ("trolley_roll_loop", "loop", "Trolley wheels rolling (pitch rises with speed)", -15.0, 0.2, [
        ("rolling, pitched down", lambda: pitched(L(LOOPS + "rolling.ogg"), 0.8)),
        ("loops noise 3", lambda: L(LOOPS + "noise_03.ogg")),
        ("loops machine 1", lambda: L(LOOPS + "machine_01.ogg")),
    ]),
    ("water_gush_loop", "loop", "Water pouring in from the inlet", -15.0, 0.5, [
        ("rubberduck v2 water 2", lambda: L(V2 + "sfx100v2_loop_water_02.ogg")),
        ("rubberduck v2 water 3", lambda: L(V2 + "sfx100v2_loop_water_03.ogg")),
        ("water loop 1", lambda: L(WATER + "loop_water_01.ogg")),
        ("water loop 3", lambda: L(WATER + "loop_water_03.ogg")),
    ]),
    ("spray_loop", "loop", "Spray from the burst water main", -13.0, 0.3, [
        ("loops rain", lambda: L(LOOPS + "rain.ogg")),
        ("rain loop", lambda: L(WATER + "loop_rain.ogg")),
        ("loops noise 1", lambda: L(LOOPS + "noise_01.ogg")),
        ("water boiling", lambda: L(LOOPS + "water_boiling.ogg")),
        ("steam hiss 1 + water flowing", lambda: B.mix((L("oga/steam_hisses/steam hisses - Marker #1.wav"), 0, -4),
                                                       (L(LOOPS + "water_flowing.ogg"), 0, 0))),
        ("air 1", lambda: L(V2 + "sfx100v2_air_01.ogg")),
    ]),
    ("creak_loop", "loop", "Corridor floor creaking under load", -16.0, 0.5, [
        ("RPG creaks, scattered", scattered([RPG + "creak1.ogg", RPG + "creak2.ogg", RPG + "creak3.ogg"], 6.0, 6, (-8, 0))),
        ("tree creak, lower", lambda: pitched(L("oga/tree_creak.ogg"), 0.75)),
        ("door creaks, scattered", scattered([RPG + "doorOpen_1.ogg", RPG + "doorOpen_2.ogg"], 6.0, 4, (-6, 0))),
    ]),
    ("hum_loop", "loop", "Pump hall machinery hum", -10.0, 0.6, [
        ("rubberduck v2 machine 2", lambda: L(V2 + "sfx100v2_loop_machine_02.ogg")),
        ("loops machine 11", lambda: L(LOOPS + "machine_11.ogg")),
        ("loops pump 1", lambda: L(LOOPS + "pump_01.ogg")),
        ("loops pump 2", lambda: L(LOOPS + "pump_02.ogg")),
    ]),
    ("room_tone_loop", "loop", "Control room ambience", -10.0, 0.8, [
        ("loops ambient 3", lambda: L(LOOPS + "ambient_03.ogg")),
        ("rubberduck v2 ambient 1", lambda: L(V2 + "sfx100v2_loop_ambient_01.ogg")),
        ("rubberduck v2 ambient 4", lambda: L(V2 + "sfx100v2_loop_ambient_04.ogg")),
        ("loops ambient 2", lambda: L(LOOPS + "ambient_02.ogg")),
    ]),
    ("pit_water_loop", "loop", "Water in the maintenance pit", -12.0, 0.6, [
        ("water loop 1", lambda: L(WATER + "loop_water_01.ogg")),
        ("water loop 3", lambda: L(WATER + "loop_water_03.ogg")),
        ("bubbles 1", lambda: L(WATER + "loop_bubbles_1.ogg")),
        ("bubbles 2", lambda: L(WATER + "loop_bubbles_02.ogg")),
    ]),
    ("drips_loop", "loop", "Drips in the service tunnel", -14.0, 0.8, [
        ("plops, scattered", scattered([C100 + "plop_01.ogg", C100 + "plop_02.ogg"], 8.0, 7, (-14, -4))),
        ("bubbles, scattered", scattered([WATER + "bubble_01.ogg", WATER + "bubble_02.ogg", WATER + "bubble_03.ogg"], 8.0, 7, (-14, -4))),
        ("rubberduck v2 water 3", lambda: L(V2 + "sfx100v2_loop_water_03.ogg")),
    ]),
    ("truck_engine_loop", "loop", "Extraction truck idling, then leaving", -10.0, 0.5, [
        ("Kenney space engine low 0", lambda: L(SCI + "spaceEngineLow_000.ogg")),
        ("Kenney space engine low 2", lambda: L(SCI + "spaceEngineLow_002.ogg")),
        ("Kenney space engine large 0", lambda: L(SCI + "spaceEngineLarge_000.ogg")),
        ("Kenney engine circular 2", lambda: L(SCI + "engineCircular_002.ogg")),
        ("highway (passing traffic)", lambda: L(V2 + "sfx100v2_loop_highway.ogg")),
        ("construction site", lambda: L(V2 + "sfx100v2_loop_construction_site.ogg")),
        ("loops machine 6, lower", lambda: pitched(L(LOOPS + "machine_06.ogg"), 0.7)),
    ]),
    ("grit_loop", "loop", "Grit pouring from the cracks when overloaded", -18.0, 0.3, [
        ("stones only, denser", scattered([V2 + "sfx100v2_stones_%02d.ogg" % i for i in (1, 2, 3)], 4.0, 22)),
        ("rock falls only, sparse", scattered([BFH + "bfh1_rock_falling_%02d.ogg" % i for i in (6, 7, 8)], 4.0, 8)),
    ]),
    ("ratchet_loop", "loop", "Wrench ratcheting (bolts, valves)", -20.0, 0.0, [
        ("metal latch x4/s", lambda: _ratchet(T(RPG + "metalLatch.ogg"), 4)),
        ("metal click x6/s", lambda: _ratchet(T(RPG + "metalClick.ogg"), 6)),
        ("rubberduck switch x4/s", lambda: _ratchet(T(C100 + "switch_01.ogg"), 4)),
    ]),
]


def _ratchet(click, per_second):
    out = np.zeros(B.SR)
    for i in range(per_second):
        c = click * B.db(B.rng.uniform(-3, 0))
        j = int(i * B.SR / per_second)
        out[j:j + len(c)] += c[: B.SR - j]
    return out


def _read(path):
    x, sr = sf.read(path, always_2d=True)
    return x.mean(axis=1)


def _current(name, kind):
    if kind == "var":
        i, clips = 1, []
        while os.path.exists(os.path.join(SFX, "%s_%d.wav" % (name, i))):
            clips.append(_read(os.path.join(SFX, "%s_%d.wav" % (name, i))))
            i += 1
        return clips
    return _read(os.path.join(SFX, name + ".wav"))


def _render(kind, x, level, fade, processed):
    if kind == "var":
        gap = np.zeros(int(0.5 * B.SR))
        clips = x if processed else [B.norm_peak(B.fade_out(B.trim(c)), level) for c in x]
        return np.concatenate([np.concatenate([c, gap]) for c in clips])
    if kind == "one":
        return x if processed else B.norm_peak(B.fade_out(B.trim(x)), level)
    if not processed:
        if fade > 0:
            x = B.loop(x, min(fade, len(x) / B.SR / 3))
        x = B.norm_rms(x, level)
    # Tile so the loop point is heard a few times.
    return np.tile(x, max(2, int(np.ceil(9.0 * B.SR / len(x)))))


def render(out):
    os.makedirs(os.path.join(out, "files"), exist_ok=True)
    manifest = []
    for name, kind, where, level, fade, alts in SLOTS:
        entry = {"slot": name, "kind": kind, "where": where, "cands": []}
        cands = [("current", lambda n=name, k=kind: _current(n, k), True)] + [(a, f, False) for a, f in alts]
        for i, (label, src, processed) in enumerate(cands):
            try:
                y = _render(kind, src(), level, fade, processed)
            except Exception as e:  # a missing file shouldn't stop the page
                print("skip %s / %s: %s" % (name, label, e))
                continue
            rel = "files/%s__%d.wav" % (name, i)
            sf.write(os.path.join(out, rel), np.clip(y, -1, 1), B.SR, subtype="PCM_16")
            entry["cands"].append({"label": label, "file": rel})
        manifest.append(entry)
        print("rendered %-20s %d options" % (name, len(entry["cands"])))
    with open(os.path.join(out, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1)


def serve(out):
    page = os.path.join(os.path.dirname(__file__), "audition_page.html")

    class Handler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *a, **k):
            super().__init__(*a, directory=out, **k)

        def do_GET(self):
            if self.path in ("/", "/index.html"):
                with open(page, "rb") as f:
                    body = f.read()
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            elif self.path == "/picks.json" and not os.path.exists(os.path.join(out, "picks.json")):
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b"{}")
            else:
                super().do_GET()

        def do_POST(self):
            if self.path != "/picks":
                self.send_error(404)
                return
            data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            with open(os.path.join(out, "picks.json"), "w", encoding="utf-8") as f:
                json.dump(data, f, indent=1)
            self.send_response(204)
            self.end_headers()

        def log_message(self, *a):
            pass

    print("Listening page: http://localhost:%d  (Ctrl+C to stop)" % PORT)
    http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()


if __name__ == "__main__":
    B.PACKS = sys.argv[1]
    out = os.path.join(sys.argv[1], "_audition")
    if "--serve" not in sys.argv:
        render(out)
    serve(out)
