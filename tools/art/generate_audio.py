#!/usr/bin/env python3
"""Procedural ORIGINAL audio for Ashen Crowns: sound effects and two music
loops, synthesised from scratch with numpy/scipy (no samples, no downloads)
and encoded to Ogg Vorbis with ffmpeg so the repository stays small.

  assets/audio/sfx/*.ogg    short effects (mono, 44.1 kHz)
  assets/audio/music/*.ogg  menu_theme, game_theme: seamless loops

Everything is seeded: running it again gives the same sounds.
Run from tools/art:  python3 generate_audio.py
"""
import os
import shutil
import subprocess
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_SFX = os.path.join(ROOT, "assets", "audio", "sfx")
OUT_MUSIC = os.path.join(ROOT, "assets", "audio", "music")
OUT_AMB = os.path.join(ROOT, "assets", "audio", "ambience")
RNG = np.random.default_rng(23)


# --- Building blocks ---------------------------------------------------------------------

def t_axis(seconds):
    return np.arange(int(seconds * SR)) / SR


def env_ad(n, attack, decay_rate):
    """Fast attack (s), exponential decay (1/s)."""
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t * decay_rate)


def env_adsr(n, a, d, s, r):
    """Linear ADSR over n samples (a, d, r in seconds; s level)."""
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    ns = max(n - na - nd - nr, 0)
    e = np.concatenate([np.linspace(0, 1, na, endpoint=False), np.linspace(1, s, nd, endpoint=False),
                        np.full(ns, s), np.linspace(s, 0, nr)])
    return np.pad(e, (0, max(0, n - len(e))))[:n]


def noise(seconds):
    return RNG.uniform(-1, 1, int(seconds * SR))


def band(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def lowpass(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, btype="low", fs=SR, output="sos"), x)


def highpass(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, btype="high", fs=SR, output="sos"), x)


def sine(freq, seconds, phase=0.0):
    t = t_axis(seconds)
    if np.ndim(freq):
        return np.sin(2 * np.pi * np.cumsum(freq) / SR + phase)
    return np.sin(2 * np.pi * freq * t + phase)


def glide(f0, f1, seconds, curve=1.0):
    n = int(seconds * SR)
    k = np.linspace(0, 1, n) ** curve
    return f0 * (f1 / f0) ** k


def pluck(freq, seconds, bright=1.0, decay=3.0, harmonics=10):
    """A lute/harp-like pluck: harmonics that die faster the higher they are."""
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for h in range(1, harmonics + 1):
        if freq * h > SR / 2.2:
            break
        amp = (1.0 / h ** (1.4 - 0.4 * bright)) * (1 if h % 2 else 0.7)
        out += amp * np.sin(2 * np.pi * freq * h * t * (1 + 0.0004 * h)) * np.exp(-t * decay * (0.6 + 0.5 * h))
    out *= np.clip(t / 0.003, 0, 1)
    return out


def bell(freq, seconds, decay=2.5):
    t = t_axis(seconds)
    ratios = [(1.0, 1.0), (2.01, 0.5), (2.76, 0.35), (4.07, 0.2), (5.43, 0.12)]
    out = sum(a * np.sin(2 * np.pi * freq * r * t) * np.exp(-t * decay * r ** 0.7) for r, a in ratios)
    return out * np.clip(t / 0.002, 0, 1)


def brass(freq, seconds, vib=4.5, bright=0.8):
    """A horn-ish tone: sawtooth-rich partials with a soft filter and vibrato."""
    t = t_axis(seconds)
    f = freq * (1 + 0.006 * np.sin(2 * np.pi * vib * t) * np.clip(t / 0.3, 0, 1))
    ph = 2 * np.pi * np.cumsum(f) / SR
    out = sum((1.0 / h) * np.sin(h * ph) for h in range(1, 9))
    out = lowpass(out, 600 + 2200 * bright)
    return out


def pad(freq, seconds, detune=0.004):
    """Soft string-like pad: a few detuned triangle-ish voices."""
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for d in (-detune, 0.0, detune):
        ph = 2 * np.pi * freq * (1 + d) * t
        out += np.sin(ph) + 0.25 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph)
    return out / 3


def flute(freq, seconds):
    t = t_axis(seconds)
    f = freq * (1 + 0.005 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.15) / 0.3, 0, 1))
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.05 * np.sin(3 * ph)
    breath = band(noise(seconds), freq * 0.8, min(freq * 3, 15000)) * 0.08
    return tone + breath


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(buf, sound, start_s, gain=1.0):
    """Adds `sound` into `buf` at start_s (clips at the end)."""
    i = int(start_s * SR)
    if i >= len(buf):
        return
    n = min(len(sound), len(buf) - i)
    buf[i:i + n] += sound[:n] * gain


def normalize(x, peak=0.89):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 0 else x


def fade_tail(x, seconds=0.02):
    n = min(int(seconds * SR), len(x))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def reverb(x, seconds=1.2, wet=0.25, seed=5):
    """A cheap convolution reverb with a decaying-noise impulse response."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    ir = rng.uniform(-1, 1, n) * np.exp(-np.arange(n) / SR * (6.0 / seconds))
    ir = lowpass(ir, 5000)
    ir /= np.sqrt(np.sum(ir ** 2))
    wet_sig = np.pad(signal.fftconvolve(x, ir), (0, 1))[:len(x) + n]
    out = np.pad(x, (0, n)) * (1 - wet) + wet_sig * wet
    return out


def note(name):
    """'A3' -> Hz."""
    names = {"C": -9, "C#": -8, "Db": -8, "D": -7, "D#": -6, "Eb": -6, "E": -5, "F": -4, "F#": -3, "Gb": -3,
             "G": -2, "G#": -1, "Ab": -1, "A": 0, "A#": 1, "Bb": 1, "B": 2}
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((names[pitch] + (octave - 4) * 12) / 12)


# --- Sound effects ----------------------------------------------------------------------

def sfx_ui_click():
    n = int(0.07 * SR)
    tick = band(noise(0.07), 1800, 5200) * env_ad(n, 0.0005, 90)
    knock = sine(glide(900, 520, 0.07), 0.07) * env_ad(n, 0.001, 60) * 0.6
    return mix(tick, knock)


def sfx_sword_hit():
    d = 0.32
    n = int(d * SR)
    clang = sum(a * np.sin(2 * np.pi * f * t_axis(d)) for f, a in ((1870, 1), (2630, 0.7), (3510, 0.5), (4980, 0.3)))
    clang *= env_ad(n, 0.0008, 16)
    scrape = band(noise(d), 2500, 8000) * env_ad(n, 0.0005, 40) * 1.2
    thud = lowpass(noise(d), 300) * env_ad(n, 0.001, 35) * 2.0
    return mix(clang * 0.5, scrape, thud)


def sfx_bolt():
    d = 0.38
    n = int(d * SR)
    whoosh = band(noise(d), 600, 3500) * env_adsr(n, 0.04, 0.1, 0.5, 0.2)
    whoosh *= np.linspace(0.4, 1.0, n)
    zing = sine(glide(1500, 420, d, 0.6), d) * env_ad(n, 0.003, 9) * 0.35
    shimmer = sine(glide(2400, 900, d), d) * env_ad(n, 0.004, 14) * 0.15
    return mix(whoosh, zing, shimmer)


def sfx_creature_hit():
    d = 0.28
    n = int(d * SR)
    thump = sine(glide(160, 70, d), d) * env_ad(n, 0.001, 22)
    flesh = band(noise(d), 300, 1800) * env_ad(n, 0.001, 30) * 0.9
    growl = band(noise(d), 120, 400) * env_ad(n, 0.01, 12) * 0.6
    return mix(thump, flesh, growl)


def sfx_death():
    d = 0.75
    n = int(d * SR)
    groan = sine(glide(220, 90, d, 0.7), d) * env_adsr(n, 0.02, 0.2, 0.6, 0.45)
    groan = lowpass(groan + 0.4 * np.sign(groan) * groan ** 2, 900)
    fall = lowpass(noise(d), 400) * env_ad(n, 0.002, 12)
    fall = np.roll(fall, int(0.32 * SR)) * (np.arange(n) > 0.32 * SR)
    return mix(groan * 0.8, fall * 1.6)


def sfx_chop():
    d = 0.3
    n = int(d * SR)
    knock = sum(a * np.sin(2 * np.pi * f * t_axis(d)) for f, a in ((420, 1.0), (760, 0.5), (1130, 0.3)))
    knock *= env_ad(n, 0.0005, 30)
    crack = band(noise(d), 1500, 6000) * env_ad(n, 0.0003, 70)
    return mix(knock * 0.8, crack)


def sfx_mine():
    d = 0.4
    n = int(d * SR)
    ting = bell(2150, d, decay=9) * 0.6 + bell(3300, d, decay=14) * 0.3
    hit = band(noise(d), 2000, 9000) * env_ad(n, 0.0003, 80)
    rock = lowpass(noise(d), 700) * env_ad(n, 0.001, 30) * 1.4
    return mix(ting, hit, rock)


def sfx_hammer():
    d = 0.26
    n = int(d * SR)
    wood = sum(a * np.sin(2 * np.pi * f * t_axis(d)) for f, a in ((240, 1.0), (590, 0.45), (980, 0.2)))
    wood *= env_ad(n, 0.0005, 32)
    nail = sine(1650, d) * env_ad(n, 0.0005, 45) * 0.25
    click = band(noise(d), 1000, 4000) * env_ad(n, 0.0003, 90) * 0.8
    return mix(wood, nail, click)


def sfx_building_complete():
    d = 1.2
    out = np.zeros(int(d * SR))
    for i, (nm, s) in enumerate((("D4", 0.0), ("F#4", 0.12), ("A4", 0.24), ("D5", 0.38))):
        at(out, pluck(note(nm), d - s, bright=0.8, decay=2.5), s, 0.9 - i * 0.1)
    at(out, sfx_hammer(), 0.0, 0.7)
    return reverb(out, 0.8, 0.2)[:int(1.5 * SR)]


def sfx_building_collapse():
    d = 1.6
    n = int(d * SR)
    rumble = lowpass(noise(d), 180, 3) * env_adsr(n, 0.03, 0.3, 0.6, 1.0) * 3.0
    debris = np.zeros(n)
    for _ in range(26):
        s = RNG.uniform(0.05, 1.1)
        f = RNG.uniform(400, 2600)
        dd = RNG.uniform(0.04, 0.15)
        piece = band(noise(dd), f * 0.7, f * 1.4) * env_ad(int(dd * SR), 0.0005, 40) * RNG.uniform(0.3, 0.9)
        at(debris, piece, s)
    crack = band(noise(d), 300, 3000) * env_ad(n, 0.001, 8) * 1.2
    return reverb(mix(rumble, debris, crack), 1.0, 0.2)[:int(2.0 * SR)]


def sfx_unit_trained():
    d = 0.9
    out = np.zeros(int(d * SR))
    at(out, brass(note("A3"), 0.22) * env_adsr(int(0.22 * SR), 0.02, 0.05, 0.8, 0.08), 0.0, 0.8)
    at(out, brass(note("E4"), 0.5) * env_adsr(int(0.5 * SR), 0.02, 0.1, 0.7, 0.25), 0.2, 0.9)
    return reverb(out, 0.7, 0.2)[:int(1.2 * SR)]


def sfx_research_done():
    d = 1.4
    out = np.zeros(int(d * SR))
    for i, nm in enumerate(("A4", "C5", "E5", "A5")):
        at(out, bell(note(nm), d - i * 0.1, decay=3.0), i * 0.1, 0.5)
    return reverb(out, 1.2, 0.3)[:int(2.0 * SR)]


def sfx_spell():
    d = 0.9
    n = int(d * SR)
    sweep = band(noise(d), 800, 6000) * env_adsr(n, 0.15, 0.2, 0.4, 0.4)
    tone = sine(glide(330, 990, d, 0.5), d) * env_adsr(n, 0.08, 0.2, 0.5, 0.4) * 0.5
    tone2 = sine(glide(495, 1485, d, 0.5), d) * env_adsr(n, 0.1, 0.2, 0.4, 0.4) * 0.3
    am = 0.7 + 0.3 * np.sin(2 * np.pi * 14 * t_axis(d))
    return reverb(mix(sweep * 0.6, tone * am, tone2 * am), 0.9, 0.3)[:int(1.3 * SR)]


def sfx_heal():
    d = 1.3
    out = np.zeros(int(d * SR))
    for i, nm in enumerate(("E5", "G#5", "B5", "E6", "B5", "E6")):
        at(out, bell(note(nm), 0.9, decay=4.0), i * 0.07, 0.35)
    shimmer = band(noise(d), 5000, 12000) * env_adsr(int(d * SR), 0.2, 0.3, 0.3, 0.6) * 0.15
    return reverb(mix(out, shimmer), 1.2, 0.35)[:int(1.8 * SR)]


def sfx_level_up():
    d = 1.6
    out = np.zeros(int(d * SR))
    seq = (("C4", 0.0, 0.18), ("E4", 0.14, 0.18), ("G4", 0.28, 0.18), ("C5", 0.42, 0.9))
    for nm, s, ln in seq:
        at(out, brass(note(nm), ln) * env_adsr(int(ln * SR), 0.015, 0.05, 0.8, min(0.3, ln * 0.4)), s, 0.7)
        at(out, bell(note(nm) * 2, 0.8, decay=4.0), s, 0.25)
    return reverb(out, 1.0, 0.25)[:int(2.2 * SR)]


def sfx_coin():
    d = 0.5
    out = np.zeros(int(d * SR))
    at(out, bell(1980, 0.4, decay=10), 0.0, 0.5)
    at(out, bell(2640, 0.4, decay=10), 0.06, 0.45)
    return out


def sfx_horn():
    d = 1.9
    out = np.zeros(int(d * SR))
    for nm, s, ln in (("D3", 0.0, 0.55), ("A3", 0.55, 1.2)):
        tone = brass(note(nm), ln, vib=4.0, bright=0.5) + 0.5 * brass(note(nm) / 2, ln, vib=4.0, bright=0.3)
        at(out, tone * env_adsr(int(ln * SR), 0.09, 0.1, 0.85, 0.35), s, 0.8)
    return reverb(out, 1.6, 0.35)[:int(2.6 * SR)]


def sfx_victory():
    d = 3.6
    out = np.zeros(int(d * SR))
    seq = (("D4", 0.0, 0.3), ("F#4", 0.3, 0.3), ("A4", 0.6, 0.3), ("D5", 0.9, 0.5), ("B4", 1.4, 0.3),
           ("D5", 1.7, 1.6))
    for nm, s, ln in seq:
        at(out, brass(note(nm), ln, bright=0.9) * env_adsr(int(ln * SR), 0.02, 0.05, 0.8, min(0.4, ln * 0.4)), s, 0.6)
    for nm in ("D3", "A3", "F#4"):
        at(out, pad(note(nm), 1.8) * env_adsr(int(1.8 * SR), 0.1, 0.2, 0.7, 0.9), 1.7, 0.25)
    for s in (0.0, 0.6, 0.9, 1.7):
        at(out, _drum(90, 0.4), s, 0.8)
    return reverb(out, 1.5, 0.3)[:int(4.5 * SR)]


def sfx_defeat():
    d = 4.0
    out = np.zeros(int(d * SR))
    seq = (("A3", 0.0, 0.6), ("G3", 0.6, 0.6), ("F3", 1.2, 0.6), ("E3", 1.8, 1.8))
    for nm, s, ln in seq:
        at(out, brass(note(nm), ln, vib=3.0, bright=0.35) * env_adsr(int(ln * SR), 0.06, 0.1, 0.75, min(0.6, ln * 0.4)), s, 0.6)
    for nm in ("A2", "C3", "E3"):
        at(out, pad(note(nm), 3.6) * env_adsr(int(3.6 * SR), 0.4, 0.4, 0.6, 1.5), 0.0, 0.2)
    at(out, _drum(60, 1.0), 1.8, 0.9)
    return reverb(out, 2.0, 0.35)[:int(5.0 * SR)]


SFX = {
    "ui_click": sfx_ui_click, "sword_hit": sfx_sword_hit, "bolt": sfx_bolt, "creature_hit": sfx_creature_hit,
    "death": sfx_death, "chop": sfx_chop, "mine": sfx_mine, "hammer": sfx_hammer,
    "building_complete": sfx_building_complete, "building_collapse": sfx_building_collapse,
    "unit_trained": sfx_unit_trained, "research_done": sfx_research_done, "spell": sfx_spell, "heal": sfx_heal,
    "level_up": sfx_level_up, "coin": sfx_coin, "horn": sfx_horn, "victory": sfx_victory, "defeat": sfx_defeat,
}


# --- Music ------------------------------------------------------------------------------

def _drum(freq, seconds, decay=9.0):
    n = int(seconds * SR)
    body = sine(glide(freq * 1.6, freq, seconds, 0.3), seconds) * env_ad(n, 0.002, decay)
    skin = band(noise(seconds), 200, 1200) * env_ad(n, 0.001, decay * 3) * 0.3
    return body + skin


def _shaker(seconds=0.08):
    n = int(seconds * SR)
    return band(noise(seconds), 4000, 11000) * env_ad(n, 0.004, 50)


def _wrap(buf, loop_len):
    """Folds the tail past loop_len back onto the start: a seamless loop."""
    out = buf[:loop_len].copy()
    tail = buf[loop_len:]
    out[:len(tail)] += tail
    return out


CHORDS = {
    "Am": ("A2", ["A3", "C4", "E4"]), "F": ("F2", ["F3", "A3", "C4"]), "C": ("C3", ["G3", "C4", "E4"]),
    "G": ("G2", ["G3", "B3", "D4"]), "Dm": ("D3", ["F3", "A3", "D4"]), "E": ("E2", ["E3", "G#3", "B3"]),
    "Em": ("E2", ["E3", "G3", "B3"]), "Bb": ("Bb2", ["F3", "Bb3", "D4"]), "Gm": ("G2", ["G3", "Bb3", "D4"]),
    "A": ("A2", ["A3", "C#4", "E4"]),
}


def music_menu():
    """Calm A-minor theme, 60 bpm, 16 bars of 4 beats = 64 s: pad, harp
    arpeggios, a flute melody over the second half, soft frame drum."""
    beat = 1.0
    bars = ["Am", "F", "C", "G", "Am", "F", "Dm", "E", "Am", "F", "C", "G", "F", "Dm", "E", "Am"]
    melody = {   # bar -> [(beat, note, length in beats)]
        8: [(0, "E5", 1.5), (1.5, "D5", 0.5), (2, "C5", 2)], 9: [(0, "A4", 1), (1, "C5", 1), (2, "F5", 2)],
        10: [(0, "E5", 1.5), (1.5, "G5", 0.5), (2, "E5", 1), (3, "C5", 1)], 11: [(0, "D5", 3), (3, "B4", 1)],
        12: [(0, "C5", 1), (1, "A4", 1), (2, "F4", 1), (3, "A4", 1)], 13: [(0, "D5", 2), (2, "F5", 2)],
        14: [(0, "E5", 2), (2, "G#4", 2)], 15: [(0, "A4", 4)],
    }
    loop = int(len(bars) * 4 * beat * SR)
    buf = np.zeros(loop + int(6 * SR))
    for i, name in enumerate(bars):
        root, tones = CHORDS[name]
        s = i * 4 * beat
        ln = 4 * beat + 1.0
        for nm in tones:
            at(buf, pad(note(nm), ln) * env_adsr(int(ln * SR), 0.8, 0.5, 0.75, 1.2), s, 0.08)
        at(buf, pad(note(root), ln) * env_adsr(int(ln * SR), 0.6, 0.5, 0.8, 1.2), s, 0.1)
        arp = [tones[0], tones[1], tones[2], tones[1], note_up(tones[0]), tones[2], tones[1], tones[2]]
        for k, nm in enumerate(arp):
            at(buf, pluck(note(nm), 2.5, bright=0.6, decay=2.0), s + k * 0.5 * beat, 0.11)
        at(buf, _drum(70, 0.8, 6.0), s, 0.18)
        at(buf, _drum(70, 0.8, 6.0), s + 2.5 * beat, 0.1)
        for nb, nm, nl in melody.get(i, []):
            ln = nl * beat
            at(buf, flute(note(nm), ln + 0.3) * env_adsr(int((ln + 0.3) * SR), 0.06, 0.1, 0.8, 0.3), s + nb * beat, 0.14)
    out = _wrap(buf, loop)
    out = reverb(np.concatenate([out, out]), 2.2, 0.3)
    out = out[loop:2 * loop]   # the second pass: the reverb tail of the end is already in its start
    return normalize(out, 0.7)


def note_up(nm):
    return nm[:-1] + str(int(nm[-1]) + 1)


def music_game():
    """In-game ambient, D minor, 80 bpm, 28 bars = 84 s: drone, lute plucks,
    a sparse low flute melody, a soft hand drum and shaker."""
    beat = 0.75
    bars = ["Dm", "Dm", "Bb", "C", "Dm", "Gm", "A", "A", "Dm", "F", "C", "Dm", "Bb", "Gm", "A", "A",
            "Dm", "Bb", "F", "C", "Gm", "Dm", "A", "Dm", "Bb", "C", "A", "Dm"]
    melody = {
        4: [(0, "A4", 2), (2, "F4", 1), (3, "E4", 1)], 5: [(0, "D4", 3), (3, "G4", 1)],
        6: [(0, "E4", 4)], 7: [(0, "C#5", 2), (2, "A4", 2)],
        12: [(0, "D5", 2), (2, "C5", 1), (3, "Bb4", 1)], 13: [(0, "A4", 2), (2, "G4", 2)],
        14: [(0, "E4", 2), (2, "G4", 1), (3, "F4", 1)], 15: [(0, "E4", 4)],
        20: [(0, "G4", 1), (1, "Bb4", 1), (2, "D5", 2)], 21: [(0, "C5", 1), (1, "A4", 1), (2, "F4", 2)],
        22: [(0, "E4", 2), (2, "C#5", 2)], 23: [(0, "D5", 4)],
    }
    loop = int(len(bars) * 4 * beat * SR)
    buf = np.zeros(loop + int(6 * SR))
    drone_len = len(bars) * 4 * beat + 2
    drone = pad(note("D2"), drone_len, 0.002) + 0.6 * pad(note("A2"), drone_len, 0.002)
    drone *= 0.75 + 0.25 * np.sin(2 * np.pi * t_axis(drone_len) / (len(bars) * 4 * beat) * 4)
    at(buf, lowpass(drone, 500), 0.0, 0.06)
    pattern = [0, 2, 1, 2, 0, 2, 1, 2]
    for i, name in enumerate(bars):
        root, tones = CHORDS[name]
        s = i * 4 * beat
        at(buf, pluck(note(root), 3.0, bright=0.4, decay=1.6), s, 0.16)
        for k, idx in enumerate(pattern):
            if (i + k) % 7 == 6:
                continue   # a gap now and then keeps it breathing
            at(buf, pluck(note(tones[idx]), 1.8, bright=0.7, decay=2.6), s + k * 0.5 * beat, 0.085)
        at(buf, _drum(85, 0.5, 10.0), s, 0.2)
        at(buf, _drum(110, 0.4, 14.0), s + 1.5 * beat, 0.08)
        at(buf, _drum(85, 0.5, 10.0), s + 2 * beat, 0.12)
        for k in range(8):
            at(buf, _shaker(), s + k * 0.5 * beat, 0.035 if k % 2 else 0.05)
        for nb, nm, nl in melody.get(i, []):
            ln = nl * beat
            at(buf, flute(note(nm), ln + 0.3) * env_adsr(int((ln + 0.3) * SR), 0.08, 0.1, 0.8, 0.3), s + nb * beat, 0.11)
    out = _wrap(buf, loop)
    out = reverb(np.concatenate([out, out]), 1.8, 0.25)
    out = out[loop:2 * loop]
    return normalize(out, 0.7)


MUSIC = {"menu_theme": music_menu, "game_theme": music_game}


# --- Output -----------------------------------------------------------------------------

def encode(samples, path, quality):
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "x.wav")
        wavfile.write(wav, SR, (np.clip(samples, -1, 1) * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", str(quality), path],
                       check=True)


# ---------------------------------------------------------------------------
# Ambience loops (atmosphere pass): quiet beds under the music, chosen by the
# region and the time of day (scripts/world/atmosphere.gd).
# ---------------------------------------------------------------------------
AMB_SECONDS = 24.0


def _loopify(x, fade_s=2.0):
    """Crossfades the extra tail into the start: a seamless loop of len - fade."""
    f = int(fade_s * SR)
    out = x[:-f].copy()
    ramp = np.linspace(0, 1, f)
    out[:f] = out[:f] * ramp + x[-f:] * (1 - ramp)
    return out


def _wind(seconds, lo, hi, swell_hz, seed):
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    w = band(rng.standard_normal(n), lo, hi)
    t = np.arange(n) / SR
    swell = 0.55 + 0.45 * np.sin(2 * np.pi * swell_hz * t + 1.3) * np.sin(2 * np.pi * swell_hz * 0.37 * t)
    return w * swell


def amb_day():
    total = AMB_SECONDS + 2.0
    x = _wind(total, 120, 900, 0.09, 11) * 0.5
    rng = np.random.default_rng(12)
    for _ in range(14):                       # distant birds: short gliding chirps
        start = rng.uniform(0.5, total - 2)
        f0 = rng.uniform(2400, 3600)
        for k in range(rng.integers(2, 5)):
            fr = glide(f0, f0 * rng.uniform(1.15, 1.4), 0.07)
            chirp = np.sin(2 * np.pi * np.cumsum(fr) / SR) * env_ad(len(fr), 0.005, 40)
            at(x, chirp, start + k * 0.11, 0.18)
    return _loopify(lowpass(x, 6000))


def amb_night():
    total = AMB_SECONDS + 2.0
    x = _wind(total, 80, 500, 0.06, 21) * 0.3
    rng = np.random.default_rng(22)
    t_trill = np.arange(int(0.045 * SR)) / SR
    for voice, (freq, gap) in enumerate(((4300, 0.9), (4700, 1.3), (3900, 1.7))):
        tpos = rng.uniform(0, 0.5)
        while tpos < total - 1:
            for k in range(3):                # a cricket chirp: three fast pulses
                pulse = np.sin(2 * np.pi * freq * t_trill) * np.sin(np.pi * t_trill / t_trill[-1]) ** 2
                at(x, pulse, tpos + k * 0.06, 0.09)
            tpos += gap * rng.uniform(0.8, 1.2)
    return _loopify(x)


def amb_ash():
    total = AMB_SECONDS + 2.0
    x = _wind(total, 60, 380, 0.05, 31) * 0.9          # low howling wind
    x += _wind(total, 500, 1400, 0.11, 32) * 0.15
    rng = np.random.default_rng(33)
    for _ in range(70):                                  # embers crackling
        n = int(rng.uniform(0.004, 0.012) * SR)
        crack = highpass(rng.standard_normal(n), 2000) * env_ad(n, 0.0005, 300)
        at(x, crack, rng.uniform(0.2, total - 0.2), rng.uniform(0.15, 0.4))
    return _loopify(x)


AMBIENCE = {"amb_day": amb_day, "amb_night": amb_night, "amb_ash": amb_ash}


def main_ambience():
    os.makedirs(OUT_AMB, exist_ok=True)
    for name, fn in AMBIENCE.items():
        x = normalize(highpass(fn(), 40), 0.6)
        encode(x, os.path.join(OUT_AMB, name + ".ogg"), 2)
        print("amb   %-18s %.1f s" % (name, len(x) / SR))


def main():
    if shutil.which("ffmpeg") is None:
        raise SystemExit("ffmpeg is needed to encode Ogg Vorbis")
    os.makedirs(OUT_SFX, exist_ok=True)
    os.makedirs(OUT_MUSIC, exist_ok=True)
    for name, fn in SFX.items():
        x = fade_tail(normalize(highpass(fn(), 40)))
        encode(x, os.path.join(OUT_SFX, name + ".ogg"), 4)
        print("sfx   %-18s %.2f s" % (name, len(x) / SR))
    for name, fn in MUSIC.items():
        x = fn()
        x = highpass(np.concatenate([x, x]), 30)[len(x):]   # filtered as a loop: no seam
        encode(x, os.path.join(OUT_MUSIC, name + ".ogg"), 2)
        print("music %-18s %.1f s" % (name, len(x) / SR))
    main_ambience()


if __name__ == "__main__":
    main()
