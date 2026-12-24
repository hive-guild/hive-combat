#!/usr/bin/env python3
"""Writes the addon's own proc sounds (HIVECombat/Media/Sounds/*.ogg): short synthesized cues, no samples.

A chime is a struck bar: a sine with two quieter inharmonic partials and an exponential decay. The
count chimes play one rising note per seal. Needs numpy and ffmpeg.

usage: python3 -I tools/sounds.py [Name ...]   (no name: all of them)

Saber.ogg in the same folder is not written here.
"""
import os
import shutil
import subprocess
import tempfile
import wave

import numpy as np

RATE = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "HIVECombat", "Media", "Sounds")


def note(freq, seconds, decay, bright=1.0):
    t = np.arange(int(RATE * seconds)) / RATE
    tone = np.sin(2 * np.pi * freq * t)
    tone += 0.32 * bright * np.sin(2 * np.pi * freq * 2.76 * t) * np.exp(-t * decay * 2.2)
    tone += 0.14 * bright * np.sin(2 * np.pi * freq * 5.40 * t) * np.exp(-t * decay * 4.0)
    attack = np.minimum(1.0, t / 0.004)
    return tone * np.exp(-t * decay) * attack


def mix(parts, seconds):
    out = np.zeros(int(RATE * seconds))
    for start, samples, gain in parts:
        i = int(RATE * start)
        n = min(len(samples), len(out) - i)
        out[i:i + n] += samples[:n] * gain
    return out


def chime(freqs, step=0.085, tail=0.75):
    parts = [(i * step, note(f, tail, 6.5), 0.8 + 0.2 * i / max(1, len(freqs) - 1)) for i, f in enumerate(freqs)]
    return mix(parts, (len(freqs) - 1) * step + tail)


def gust():
    """A short rush of air: noise through a band that opens and closes."""
    seconds = 0.5
    n = int(RATE * seconds)
    rng = np.random.default_rng(7)
    noise = rng.standard_normal(n)
    t = np.arange(n) / RATE
    spectrum = np.fft.rfft(noise)
    freqs = np.fft.rfftfreq(n, 1 / RATE)
    spectrum *= np.exp(-((np.log(np.maximum(freqs, 1)) - np.log(1900)) ** 2) / (2 * 0.55 ** 2))
    air = np.fft.irfft(spectrum, n)
    envelope = np.minimum(1.0, t / 0.07) * np.exp(-np.maximum(0, t - 0.07) * 9.0)
    return air / np.max(np.abs(air)) * envelope + 0.25 * mix([(0.05, note(1568, 0.4, 9.0, 0.5), 1)], seconds)


def nudge():
    """Two soft, low notes: something to do, said quietly."""
    return mix([(0, note(783.99, 0.45, 9.0, 0.25), 0.9), (0.11, note(1046.50, 0.5, 8.0, 0.25), 1.0)], 0.62)


def tick():
    return mix([(0, note(1760, 0.12, 38, 0.4), 1), (0, note(880, 0.12, 30, 0.2), 0.5)], 0.14)


def bell():
    return mix([(0, note(523.25, 1.4, 3.2, 1.4), 1), (0, note(1046.5, 1.4, 4.5, 0.6), 0.35)], 1.4)


def camera():
    """A speed camera (the pull light, PullLight.lua): two dry shutter clicks, then the flash charging up."""
    seconds = 0.62
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    rng = np.random.default_rng(11)

    def click(at, gain):
        k = int(RATE * 0.018)
        burst = rng.standard_normal(k) * np.exp(-np.arange(k) / RATE * 260)
        out = np.zeros(n)
        i = int(RATE * at)
        out[i:i + k] += burst * gain
        return out

    shutter = click(0.0, 1.0) + click(0.075, 0.7)
    # The charge: a thin whine rising from 2.2 to 6 kHz, quiet, after the shutter.
    start = 0.14
    rise = np.clip((t - start) / (seconds - start), 0, 1)
    freq = 2200 + 3800 * rise ** 0.7
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    whine = np.sin(phase) * (t > start) * (0.18 * np.minimum(1.0, (t - start) / 0.05)) * np.exp(-np.maximum(0, t - 0.5) * 30)
    return shutter + whine


def horn():
    """Two short honks of a car horn (the pull light, PullLight.lua): two reedy notes a third apart."""
    def honk(seconds):
        t = np.arange(int(RATE * seconds)) / RATE
        tone = np.zeros_like(t)
        for f in (370.0, 466.2):
            for k, gain in ((1, 1.0), (2, 0.5), (3, 0.36), (4, 0.2), (5, 0.12)):
                tone += gain * np.sin(2 * np.pi * f * k * t)
        envelope = np.minimum(1.0, t / 0.012) * np.minimum(1.0, (seconds - t) / 0.02)
        return tone * envelope
    return mix([(0, honk(0.16), 1.0), (0.22, honk(0.26), 1.0)], 0.5)


C6, E6, G6, C7, E7 = 1046.50, 1318.51, 1567.98, 2093.00, 2637.02
SOUNDS = {
    "Chime1": chime([E6]),
    "Chime2": chime([C6, G6]),
    "Chime3": chime([C6, E6, G6]),
    "Chime4": chime([C6, E6, G6, C7]),
    "Spark": chime([G6, E7], step=0.05, tail=0.45),
    "Nudge": nudge(),
    "Tick": tick(),
    "Bell": bell(),
    "Gust": gust(),
    "Camera": camera(),
    "Horn": horn(),
}


def write(name, samples):
    samples = samples / max(1e-9, np.max(np.abs(samples))) * 0.82
    fade = int(RATE * 0.02)
    samples[-fade:] *= np.linspace(1, 0, fade)
    pcm = (samples * 32767).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        path = tmp.name
    try:
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm.tobytes())
        target = os.path.join(OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", "5", target], check=True)
    finally:
        if os.path.exists(path):
            os.unlink(path)
    print("%-8s %.2f s  %5.1f kB" % (name, len(samples) / RATE, os.path.getsize(target) / 1024))


if __name__ == "__main__":
    import sys
    if not shutil.which("ffmpeg"):
        sys.exit("tools/sounds.py needs ffmpeg in PATH to encode .ogg files")
    os.makedirs(OUT, exist_ok=True)
    # Names on the command line write only those (the others' files stay as they are); none writes all.
    wanted = sys.argv[1:] or list(SOUNDS)
    unknown = [n for n in wanted if n not in SOUNDS]
    if unknown:
        sys.exit("unknown sound name(s): " + ", ".join(unknown))
    for name in wanted:
        write(name, SOUNDS[name])
