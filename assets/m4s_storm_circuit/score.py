"""Render the prototype scores for audition and the encounter's mechanic cues."""

from pathlib import Path
from functools import lru_cache
from tempfile import TemporaryDirectory
import argparse
import subprocess
import sys
import numpy as np
import soundfile as sf

OUT = Path(__file__).resolve().parents[2] / "mods/m4s_storm_circuit/resources"
RATE = 44100
TAU = 2 * np.pi


@lru_cache(maxsize=256)
def voice(kind, note, length):
    t = np.arange(length) / RATE
    f = 440 * 2 ** ((note - 69) / 12)
    p = TAU * f * t
    duration = length / RATE
    attack = 0.007
    if kind == "bass":
        y = np.sin(p) + 0.22 * np.sin(2 * p) + 0.13 * np.sin(3 * p)
        env = np.exp(-t * 3)
    elif kind == "lead":
        y = (
            np.sin(p + 0.19 * np.sin(TAU * 5 * t))
            + 0.32 * np.sin(2 * p)
            + 0.16 * np.sin(3.002 * p)
        )
        env = 0.72 + 0.28 * np.exp(-t * 4)
    elif kind == "bell":
        y = np.sin(p + 1.9 * np.sin(2.01 * p) * np.exp(-t * 6)) + 0.17 * np.sin(
            4.01 * p
        )
        env = np.exp(-t * 4)
    elif kind == "pad":
        y = np.sin(p) + 0.43 * np.sin(1.004 * p) + 0.19 * np.sin(2 * p)
        env = np.ones_like(t)
        attack = 0.12
    elif kind == "kick":
        y = np.sin(TAU * (45 * t + 7 * (1 - np.exp(-30 * t))))
        env = np.exp(-t * 14)
        attack = 0.002
    else:
        rng = np.random.default_rng(119 + note)
        noise = rng.normal(0, 0.5, length)
        high = np.diff(noise, prepend=0)
        y = high if kind == "hat" else 0.65 * noise + 0.4 * np.sin(TAU * 160 * t)
        env = np.exp(-t * (52 if kind == "hat" else 18))
        attack = 0.002
    return (
        y
        * env
        * np.minimum(1, t / attack)
        * np.minimum(1, (duration - t) / min(0.085, duration * 0.3))
    ).astype("float32")


def score(phase):
    beat = 60 / (136 if phase == 1 else 158)
    total = round(RATE * 32 * 4 * beat)
    mix = np.zeros((total, 2), np.float32)
    roots = (
        [45, 41, 48, 43, 45, 50, 41, 43]
        if phase == 1
        else [38, 41, 37, 36, 38, 34, 41, 37]
    )
    melody = [0, 7, 10, 7, 12, 10, 3, 5] if phase == 1 else [12, 7, 8, 3, 0, 6, 7, 10]

    def play(kind, n, bar, offset, duration, gain, pan=0):
        i = round((bar * 4 + offset) * beat * RATE)
        v = voice(kind, n, max(64, round(duration * beat * RATE)))
        count = min(len(v), total - i)
        if count <= 0:
            return
        mix[i : i + count, 0] += v[:count] * gain * (1 - pan)
        mix[i : i + count, 1] += v[:count] * gain * (1 + pan)

    for bar in range(32):
        root = roots[bar % 8]
        section = bar // 8
        for interval in (0, 3 if bar % 4 != 2 else 4, 7):
            play(
                "pad", root + 12 + interval, bar, 0, 3.97, 0.053, (interval - 3) * 0.08
            )
        for eighth in range(8):
            pos = eighth * 0.5
            play("hat", bar % 4, bar, pos, 0.32, 0.11 if eighth % 2 else 0.073, 0.27)
            if eighth in (0, 3, 4, 6) or (phase == 2 and eighth == 7):
                play("kick", 36, bar, pos, 0.46, 0.38)
            if eighth in (2, 6):
                play("snare", 38, bar, pos, 0.54, 0.22, -0.09)
            if (eighth + bar) % 4 != 3:
                play(
                    "bass",
                    root - 12 + (12 if eighth in (3, 7) else 0),
                    bar,
                    pos,
                    0.43,
                    0.22,
                )
            arp = [0, 3, 7, 10, 7, 12, 7, 3][(eighth + 2 * section) % 8]
            play(
                "bell",
                root + 24 + arp,
                bar,
                pos + 0.125,
                0.44,
                0.09 if section != 2 else 0.14,
                (-1) ** eighth * 0.27,
            )
        if section != 0 or bar >= 4:
            for j, pos in enumerate((0, 1.5, 2.25, 3.25)):
                n = root + 24 + melody[(j + bar + section) % 8]
                if section == 2 and j % 2:
                    continue
                play("lead", n, bar, pos, [1.3, 0.62, 0.85, 0.58][j], 0.15, -0.12)
                play("bell", n, bar, pos + 0.28, 0.44, 0.049, 0.44)
        if bar % 8 == 7:
            for k in range(4):
                play("snare", 40 + k, bar, 3 + k * 0.25, 0.20, 0.10 + 0.025 * k)
    return np.tanh(mix * 1.35) * 0.89


def cues():
    sf.write(OUT / "music/m4s_standby.ogg", np.zeros((RATE, 2)), RATE)
    for name, notes, duration in [
        ("charge", [65, 72, 79], 0.34),
        ("impact", [42, 38, 30], 0.42),
        ("clear", [76, 83], 0.23),
        ("fault", [44, 36, 31], 0.32),
        ("tick", [81], 0.115),
        ("revive", [64, 68, 71, 76], 0.62),
    ]:
        data = np.zeros(round(RATE * duration))
        for j, n in enumerate(notes):
            start = round(j * RATE * 0.055)
            y = voice("kick" if name == "impact" else "bell", n, len(data) - start)
            data[start:] += y * 0.22
        sf.write(OUT / "sfx" / ("m4s_" + name + ".wav"), data, RATE, subtype="PCM_16")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("audio_tool", type=Path, help="ffmpeg-skill scripts/audio.py")
    args = parser.parse_args()
    demos = Path(__file__).resolve().parent / "demo_music"
    demos.mkdir(exist_ok=True)
    with TemporaryDirectory() as scratch:
        for phase, name in enumerate(("copper_sky", "split_horizon"), 1):
            source = Path(scratch) / (name + ".wav")
            sf.write(source, score(phase), RATE)
            subprocess.run(
                [
                    sys.executable,
                    str(args.audio_tool),
                    str(source),
                    "-o",
                    str(demos / ("m4s_" + name + ".ogg")),
                    "--bitrate",
                    "144k",
                    "--overwrite",
                ],
                check=True,
            )
    cues()
