#!/usr/bin/env python3
"""Turns a piece of music into a background track for Listen: one level from start to end, and no seam when it repeats.

    .venv/bin/python Tools/prepare_music.py guitar ~/Downloads/guitar.mp3

writes Kotoba/Resources/Audio/music-guitar.m4a. The app offers every style of `Music` (Kotoba/Audio/Music.swift)
that has such a file. Needs ffmpeg, numpy and macOS's afconvert.
"""

import re
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parent.parent / "Kotoba" / "Resources" / "Audio"
RATE = 44_100
# How loud a finished track is. `Music.volume` in the app turns it down from here.
LOUDNESS = -20.0
# How long the end and the beginning play over each other.
BLEND = 4.0


def read(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(path), "-ac", "2", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2)


def loudness(samples):
    text = subprocess.run(["ffmpeg", "-hide_banner", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-af", "ebur128", "-f", "null", "-"],
                          input=samples.astype(np.float32).tobytes(), capture_output=True).stderr.decode()
    return float(re.findall(r"I:\s*(-?[\d.]+) LUFS", text)[-1])


def even(x):
    """Rides the level over about four seconds, slowly enough to leave single notes alone. Drops a quiet tail."""
    hop = RATE // 4
    count = len(x) // hop
    power = np.array([(x[i * hop:(i + 1) * hop] ** 2).mean() for i in range(count)])
    window = np.hanning(33)
    level = 10 * np.log10(np.convolve(np.pad(power, 16, mode="reflect"), window / window.sum(), "valid") + 1e-12)
    end = np.where(level > level.max() - 20)[0][-1] + 1
    gain = np.clip(-20 - level[:end], -14, 8)
    x = x[:end * hop]
    return x * 10 ** (np.interp(np.arange(len(x)), np.arange(end) * hop + hop / 2, gain) / 20)[:, None]


def onsets(x, hop):
    """Where notes and beats begin, to lay the end over the beginning in time."""
    mono = x.mean(axis=1)
    energy = np.sqrt(np.array([(mono[i:i + hop] ** 2).mean() for i in range(0, len(mono) - hop, hop)]))
    rise = np.maximum(np.diff(energy), 0)
    return rise - rise.mean()


def loop(x):
    """Blends the end into the beginning where the two fit best, so the last moment runs on into the first."""
    hop, blend = RATE // 100, int(BLEND * RATE)
    marks = onsets(x, hop)
    head = marks[:blend // hop]
    # The last seconds of a piece slow down or fade: they are left out.
    first, last = (len(x) - 40 * RATE) // hop, (len(x) - 8 * RATE) // hop - len(head)
    fit = [float(head @ marks[i:i + len(head)]) / (np.linalg.norm(marks[i:i + len(head)]) + 1e-9) for i in range(first, last)]
    length = (first + int(np.argmax(fit))) * hop
    ramp = np.linspace(0, np.pi / 2, blend)[:, None]
    out = x[:length].copy()
    out[:blend] = x[:blend] * np.sin(ramp) + x[length:length + blend] * np.cos(ramp)
    return out


def main():
    style, source = sys.argv[1], sys.argv[2]
    x = loop(even(read(source)))
    x = x * 10 ** ((LOUDNESS - loudness(x)) / 20)
    target = OUT / f"music-{style}.m4a"
    with tempfile.TemporaryDirectory() as folder:
        wav = Path(folder) / "music.wav"
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-c:a", "pcm_s16le", str(wav)],
                       input=x.astype(np.float32).tobytes(), check=True)
        subprocess.run(["afconvert", str(wav), str(target), "-d", "aac", "-f", "m4af", "-b", "128000", "-q", "127"], check=True)
    print(f"{target.name}: {len(x) / RATE:.1f} s, {target.stat().st_size / 1e6:.1f} MB, peak {abs(x).max():.2f}")


if __name__ == "__main__":
    main()
