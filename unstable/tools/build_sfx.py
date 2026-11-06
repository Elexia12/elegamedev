"""Build UNSTABLE's sound slots (audio/sfx/) from CC0 recordings.

    pip install soundfile numpy
    python tools/build_sfx.py <packs-dir>

<packs-dir> holds the unzipped packs listed in audio/sfx/CREDITS.md (Kenney
and OpenGameArt, all CC0). Each slot keeps the file name the game already
uses, so nothing in the scenes changes when a sound is rebuilt or replaced:
  - one-shots: leading silence trimmed, peak-normalised
  - loops (*_loop): a seamless crossfade, loudness-normalised (per slot: how
    loud it sits under its node's full_db)
  - variations: <slot>_1.wav, <slot>_2.wav… plus <slot>.tres, an
    AudioStreamRandomizer that picks one each time it plays
Everything is written mono, 16-bit, 44.1 kHz. Import settings (uncompressed,
loop mode) live in each file's .import and survive a rebuild.
The old synthesised set is still available: tools/make_sfx.py.
"""
import os
import sys

import numpy as np
import soundfile as sf

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "audio", "sfx")
PACKS = ""
rng = np.random.default_rng(11)

KENNEY_IMPACT = "kenney_impact-sounds/Audio/"
KENNEY_RPG = "kenney_rpg-audio/Audio/"
KENNEY_SCIFI = "kenney_sci-fi-sounds/Audio/"
BFH = "oga/sfx_breaking_and_falling/"
LOOPS = "oga/sfx_loops/"
V2 = "oga/sfx_100_v2/"
WATER = "oga/water-splash-slime-sfx/"
FS = "freesound/"


def load(rel):
    x, sr = sf.read(os.path.join(PACKS, rel), always_2d=True)
    x = x.mean(axis=1)
    if sr != SR:
        # Band-limited resample in the frequency domain.
        n = int(round(len(x) * SR / sr))
        spec = np.fft.rfft(x)
        keep = min(len(spec), n // 2 + 1)
        out = np.zeros(n // 2 + 1, dtype=complex)
        out[:keep] = spec[:keep]
        x = np.fft.irfft(out, n) * (n / len(x))
    return x


def db(v):
    return 10 ** (v / 20.0)


def trim(x, floor_db=-50.0):
    """Drop leading silence (keep 5 ms before the first sound)."""
    idx = np.where(np.abs(x) > db(floor_db) * (np.max(np.abs(x)) + 1e-9))[0]
    start = max(0, idx[0] - int(0.005 * SR)) if len(idx) else 0
    return x[start:]


def section(x, start, length, fade=0.05):
    a, n = int(start * SR), int(length * SR)
    y = x[a:a + n].copy()
    k = int(fade * SR)
    y[:k] *= np.linspace(0, 1, k)
    y[-k:] *= np.linspace(1, 0, k)
    return y


def cut(x, start, length):
    """A raw slice (no fades): for loops, where loop() makes the seam."""
    return x[int(start * SR):int((start + length) * SR)]


def pitched(x, factor):
    """Play `x` faster and higher (factor > 1) or slower and lower (< 1)."""
    idx = np.arange(0, len(x) - 1, factor)
    return np.interp(idx, np.arange(len(x)), x)


def highpass(x, hz, width=60.0):
    """Remove what's below `hz`, easing in over `width` Hz (a car's rumble, footsteps)."""
    spec = np.fft.rfft(x)
    freq = np.fft.rfftfreq(len(x), 1.0 / SR)
    spec *= np.clip((freq - (hz - width)) / width, 0.0, 1.0)
    return np.fft.irfft(spec, len(x))


def synth_breaths(seconds, rate, bright=1.0, voice=0.0, rough=0.0, inhale=0.4, seed=1):
    """Breaths made from filtered noise: a higher, shorter in-breath and a lower
    out-breath per cycle. `rate` breaths/s, `voice` how much throat is in the
    out-breath, `rough` how ragged it is. Starts and ends in silence, so it loops."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    freq = np.fft.rfftfreq(n, 1.0 / SR)

    def band(lo, hi):
        spec = np.fft.rfft(rng.standard_normal(n))
        spec *= np.clip((freq - lo * 0.7) / (lo * 0.3), 0, 1) * np.clip((hi * 1.3 - freq) / (hi * 0.3), 0, 1)
        y = np.fft.irfft(spec, n)
        return y / np.sqrt((y ** 2).mean())

    air_in, air_out = band(1100 * bright, 3400 * bright), band(450 * bright, 1700 * bright)
    env_in, env_out = np.zeros(n), np.zeros(n)
    cycles = max(1, int(round(seconds * rate)))
    edges = np.linspace(0, n, cycles + 1).astype(int)
    for a, b in zip(edges[:-1], edges[1:]):
        length = b - a
        split = int(length * inhale * rng.uniform(0.85, 1.15))
        gain = rng.uniform(0.75, 1.0)
        env_in[a:a + split] = np.sin(np.linspace(0, np.pi, split)) ** 2 * gain * 0.55
        env_out[a + split:b] = np.sin(np.linspace(0, np.pi, length - split)) ** 1.5 * gain
    t = np.arange(n) / SR
    pitch = 95.0 * (1.0 + 0.04 * np.sin(2 * np.pi * 0.7 * t))
    phase = np.cumsum(pitch) / SR * 2 * np.pi
    throat = sum(np.sin(phase * h) / h for h in range(1, 9))
    y = env_in * air_in + env_out * (air_out + voice * 2.0 * throat)
    if rough > 0.0:
        flutter = np.interp(t, np.arange(0, seconds + 0.03, 0.03), rng.uniform(1.0 - rough, 1.0, int(seconds / 0.03) + 2))
        y *= flutter
    return y


def synth_tick(freq=3200.0, ring=0.03, snap=0.004, body=0.0, length=0.09, seed=1):
    """A hitmarker-style tick: a sharp, bright click with a short metallic ring, no boom.
    `freq` is the ring's pitch, `ring` how long it rings (s), `snap` how long the noisy
    attack lasts (s), `body` a little low thump under it (0..1)."""
    r = np.random.default_rng(seed)
    t = np.arange(int(SR * length)) / SR
    x = np.sin(2 * np.pi * freq * t) * np.exp(-t / ring)
    x += 0.55 * np.sin(2 * np.pi * freq * 1.47 * t + 0.6) * np.exp(-t / (ring * 0.6))
    x += 1.3 * r.standard_normal(len(t)) * np.exp(-t / snap)
    if body > 0.0:
        x += body * np.sin(2 * np.pi * 420.0 * t) * np.exp(-t / 0.012)
    x *= np.clip(t / 0.0008, 0.0, 1.0)
    return highpass(x, 900.0)


def synth_thud(freq=110.0, drop=0.55, decay=0.08, knock=0.4, tick=0.0, length=0.22, seed=1):
    """A short, dull, low thud: a body blow, felt more than heard. A low sine that
    falls in pitch (`freq` down to freq * drop) and dies over `decay` s, a muffled
    noisy knock on top (`knock`, 0..1), and optionally a faint bright tick (`tick`)
    so it still reads as feedback."""
    r = np.random.default_rng(seed)
    t = np.arange(int(SR * length)) / SR
    f = freq * (drop + (1.0 - drop) * np.exp(-t / 0.03))
    phase = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(phase) * np.exp(-t / decay)
    x += 0.35 * np.sin(phase * 2.0) * np.exp(-t / (decay * 0.5))
    noise = r.standard_normal(len(t)) * np.exp(-t / 0.012)
    # Muffled: smooth the knock so it's a thump, not a hiss.
    k = np.ones(24) / 24.0
    x += knock * np.convolve(noise, k, mode="same") * 3.0
    if tick > 0.0:
        x += tick * np.sin(2 * np.pi * 2600.0 * t) * np.exp(-t / 0.008)
    x *= np.clip(t / 0.001, 0.0, 1.0)
    return x


def fade_out(x, seconds=0.03):
    k = min(len(x), int(seconds * SR))
    x = x.copy()
    x[-k:] *= np.linspace(1, 0, k)
    return x


def mix(*parts):
    """mix((signal, at_seconds, gain_db), ...)"""
    n = max(int(at * SR) + len(s) for s, at, _ in parts)
    out = np.zeros(n)
    for s, at, g in parts:
        i = int(at * SR)
        out[i:i + len(s)] += s * db(g)
    return out


def loop(x, fade=0.4):
    """Seamless loop: fold the last `fade` seconds onto the start."""
    k = int(fade * SR)
    body, tail = x[:-k].copy(), x[-k:]
    r = np.linspace(0, 1, k)
    body[:k] = body[:k] * np.sqrt(r) + tail * np.sqrt(1 - r)
    return body


def norm_peak(x, peak_db=-1.0):
    return x / (np.max(np.abs(x)) + 1e-9) * db(peak_db)


def norm_rms(x, rms_db=-20.0, peak_db=-1.0):
    x = x / (np.sqrt(np.mean(x ** 2)) + 1e-9) * db(rms_db)
    peak = np.max(np.abs(x))
    return x / peak * db(peak_db) if peak > db(peak_db) else x


def write(name, x):
    sf.write(os.path.join(OUT, name + ".wav"), np.clip(x, -1, 1), SR, subtype="PCM_16")
    print("wrote %-24s %.2f s" % (name, len(x) / SR))


def one_shot(name, x, peak_db=-1.0):
    write(name, norm_peak(fade_out(trim(x)), peak_db))


def a_loop(name, x, rms_db=-20.0, fade=0.4):
    write(name, norm_rms(loop(x, fade), rms_db))


def variations(name, clips, peak_db=-1.0):
    """<name>_1..N.wav and <name>.tres (a randomizer over them)."""
    for i, c in enumerate(clips, 1):
        one_shot("%s_%d" % (name, i), c, peak_db)
    lines = ['[gd_resource type="AudioStreamRandomizer" load_steps=%d format=3]' % (len(clips) + 1), ""]
    for i in range(1, len(clips) + 1):
        lines.append('[ext_resource type="AudioStream" path="res://audio/sfx/%s_%d.wav" id="%d"]' % (name, i, i))
    lines += ["", "[resource]", "playback_mode = 0", "random_pitch = 1.0", "random_volume_offset_db = 1.5",
              "streams_count = %d" % len(clips)]
    for i in range(len(clips)):
        lines.append('stream_%d/stream = ExtResource("%d")' % (i, i + 1))
        lines.append("stream_%d/weight = 1.0" % i)
    with open(os.path.join(OUT, name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote %-24s (%d variations)" % (name + ".tres", len(clips)))


def scatter(clips, seconds, count, gain_range=(-18, -6)):
    """Small sounds scattered over a loop-length buffer (wrapping)."""
    n = int(seconds * SR)
    out = np.zeros(n)
    for _ in range(count):
        c = clips[rng.integers(len(clips))] * db(rng.uniform(*gain_range))
        i = int(rng.uniform(0, n))
        first = min(len(c), n - i)
        out[i:i + first] += c[:first]
        out[: len(c) - first] += c[first:]
    return out


def ratchet(click, per_second):
    """One second of `click` repeating `per_second` times, each a little louder or softer."""
    out = np.zeros(SR)
    for i in range(per_second):
        c = click * db(rng.uniform(-3, 0))
        j = int(i * SR / per_second)
        out[j:j + len(c)] += c[: SR - j]
    return out


def build():
    # Picked by ear with the owner (tools/audition_sfx.py). Quieter impacts are baked in (peak -5 dB); loops are
    # turned down on their nodes (full_db), since norm_rms caps peaks and would swallow a cut here.
    k = lambda kind: [load(KENNEY_IMPACT + "%s_%03d.ogg" % (kind, i)) for i in range(5)]
    # --- Impacts (5 variations each) ---------------------------------------------
    variations("impact_heavy_metal", k("impactMetal_medium"), -5.0)
    variations("impact_light_metal", [pitched(c, 1.05) for c in k("impactTin_medium")], -5.0)
    variations("impact_crate", k("impactPlank_medium"), -5.0)
    variations("impact_concrete", [load(BFH + f) for f in
                                   ["bfh1_rock_falling_01.ogg", "bfh1_rock_falling_03.ogg", "bfh1_rock_falling_05.ogg",
                                    "bfh1_rock_falling_09.ogg", "bfh1_rock_breaking_01.ogg"]])
    variations("damage_crunch", [load(BFH + "bfh1_metal_falling_%02d.ogg" % i) for i in (1, 3, 5)], -3.0)
    # A crew member getting hurt: everyone hears it. One sound, a dull thud (the owner's pick).
    variations("hurt_hit", [fade_out(cut(trim(load("oga/100-CC0-SFX_0/hit_01.ogg")), 0, 0.12), 0.04)], -3.0)
    variations("crack_snap", [pitched(load(BFH + "bfh1_rock_breaking_%02d.ogg" % i), 0.75) for i in (1, 2, 3)])
    # --- Footsteps (Footsteps on each crew member picks one by water depth) ------
    variations("footstep_concrete", k("footstep_concrete"))
    # Ankle-deep: the same boots on concrete, with a small splash.
    variations("footstep_wet", [mix((trim(load(KENNEY_IMPACT + "footstep_concrete_%03d.ogg" % i)), 0.0, 0.0),
                                    (trim(load(WATER + "splash_%02d.ogg" % s)), 0.02, -8.0))
                                for i, s in ((0, 9), (1, 10), (2, 15))], -5.0)
    variations("wade_step", [load(WATER + "splash_%02d.ogg" % i) for i in (12, 13, 14)], -5.0)
    # The deck settling under weight: concrete crumbling, two takes from one recording.
    crumble = load(FS + "521956_stone-crumble.mp3")
    variations("deck_groan", [section(crumble, s, 1.1, fade=0.03) for s in (0.4, 1.5)])

    # --- One-shots ---------------------------------------------------------------
    one_shot("brake_clunk", mix((trim(load(KENNEY_IMPACT + "impactPlate_heavy_001.ogg")), 0.0, 0.0),
                                (trim(load(KENNEY_RPG + "metalLatch.ogg")), 0.04, -8.0)))
    one_shot("bolt_free", pitched(load(V2 + "sfx100v2_lock_open_01.ogg"), 1.15))
    hiss = trim(load("oga/steam_hisses/steam hisses - Marker #1.wav"))
    one_shot("pipe_burst", mix((trim(load("oga/100-CC0-SFX_0/slam_01.ogg")), 0.0, 0.0), (hiss, 0.03, -2.0)))
    # No boom: the floor and its steel coming down. The main fall is repeated, staggered and slowed so it lasts.
    fall = trim(load(BFH + "bfh1_falling_06.ogg"))
    rocks = [trim(load(BFH + "bfh1_rock_falling_%02d.ogg" % i)) for i in (2, 6, 9)]
    one_shot("collapse", pitched(mix((fall, 0.0, 0.0), (trim(load(BFH + "bfh1_metal_falling_02.ogg")), 0.1, -3.0),
                                     (trim(load(BFH + "bfh1_rock_breaking_03.ogg")), 0.3, -2.0),
                                     (pitched(fall, 0.9), 0.45, -3.0), (trim(load(BFH + "bfh1_falling_07.ogg")), 0.85, -5.0),
                                     (rocks[0], 1.0, -6.0), (rocks[1], 1.4, -8.0), (rocks[2], 1.9, -10.0)), 0.75))
    one_shot("tremor_rumble", section(load("oga/rumble.wav"), 6.4, 4.0, fade=0.6))

    # --- Loops -------------------------------------------------------------------
    a_loop("hoist_motor_loop", pitched(load(LOOPS + "machine_11.ogg"), 1.2), -10.0, 0.3)
    # Heavy links rattling: the steadiest 3 s of a long recording.
    a_loop("chain_loop", cut(load(FS + "199282_big-metal-chain.mp3"), 41.5, 3.0), -18.0, 0.3)
    # The owner's picks, all from one recording so it's one voice. Low-cut: a car behind it.
    breathing = FS + "breath/33939_breathing-exhausted.mp3"
    a_loop("breath_heavy_loop", pitched(highpass(cut(load(breathing), 1.0, 5.0), 250.0), 0.95), -19.0, 0.4)
    a_loop("breath_recover_loop", highpass(cut(load(breathing), 13.0, 8.0), 250.0), -24.0, 0.4)
    a_loop("trolley_roll_loop", pitched(load(LOOPS + "rolling.ogg"), 1.2), -15.0, 0.2)
    a_loop("water_gush_loop", pitched(load(WATER + "loop_water_03.ogg"), 0.8), -15.0, 0.5)
    # A hiss over running water: pressure escaping, not a tap.
    a_loop("spray_loop", mix((load("oga/steam_hisses/steam hisses - Marker #1.wav"), 0.0, -4.0),
                             (load(LOOPS + "water_flowing.ogg"), 0.0, 0.0)), -13.0, 0.3)
    a_loop("creak_loop", pitched(load("oga/tree_creak.ogg"), 0.75), -16.0, 0.5)
    a_loop("hum_loop", load(V2 + "sfx100v2_loop_machine_01.ogg"), -10.0, 0.6)
    a_loop("room_tone_loop", load(LOOPS + "ambient_01.ogg"), -10.0, 0.8)
    a_loop("pit_water_loop", load(WATER + "loop_water_02.ogg"), -12.0, 0.6)
    a_loop("drips_loop", load("oga/atmo.mp3"), -14.0, 0.8)
    a_loop("truck_engine_loop", load(KENNEY_SCIFI + "spaceEngineLow_004.ogg"), -10.0, 0.5)
    # Grit pouring out of the cracks: sparse real rock falls, scattered.
    rubble = [trim(load(BFH + "bfh1_rock_falling_%02d.ogg" % i)) for i in (6, 7, 8)]
    a_loop("grit_loop", scatter(rubble, 4.0, 8), -18.0, 0.3)
    # The wrench: a metal latch, ratcheting four times a second, then slowed and lowered.
    latch = trim(load(KENNEY_RPG + "metalLatch.ogg"))
    write("ratchet_loop", norm_rms(pitched(ratchet(latch, 4), 0.8), -20.0))

    # --- Support jack ------------------------------------------------------------
    a_loop("jack_ram_loop", ratchet(latch, 8), -16.0, 0.1)
    one_shot("jack_seat", mix((trim(load(KENNEY_IMPACT + "impactPlate_heavy_002.ogg")), 0.0, 0.0), (latch, 0.05, -6.0)))
    one_shot("jack_release", mix((latch, 0.0, 0.0), (trim(load("oga/100-CC0-SFX_0/spring_02.ogg")), 0.04, -4.0)))


if __name__ == "__main__":
    PACKS = sys.argv[1]
    build()
