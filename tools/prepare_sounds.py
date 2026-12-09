#!/usr/bin/env python3
"""Cut, loop and encode the recorded sounds and the music the game uses.

The recordings come from Freesound and the music from OpenGameArt (see
CREDITS.md for each one and its licence). Download the original files and put
them in one folder: the Freesound files as downloaded (named
"<id>__<user>__<title>.<ext>", which is how they are found here), plus
first_light_particles_0.wav and the "Underwater Theme II.wav" from
underwater_theme_ii.zip. Then run:

    python3 -m pip install numpy soundfile
    python3 tools/prepare_sounds.py <folder with the downloads>

It writes Ogg Vorbis files into audio/ambience, audio/sfx and audio/music. Cut
points are in seconds from the start of each original. Loops get a cross-fade so
they repeat without a seam; one-shots get short fades at both ends.
"""

from __future__ import annotations

import pathlib
import sys

import numpy as np
import soundfile as sf

ROOT = pathlib.Path(__file__).resolve().parent.parent
AUDIO = ROOT / "audio"

# Looping beds: source id, output, start, end, sample rate, channels, cross-fade.
LOOPS = [
    ("637083", "ambience/crickets.ogg", 1.0, 57.0, 32000, 1, 3.0),
    ("146436", "ambience/wind_grass.ogg", 20.0, 62.0, 32000, 1, 4.0),
    ("573322", "ambience/traffic.ogg", 10.0, 50.0, 22050, 1, 4.0),
    ("659001", "ambience/surf_far.ogg", 0.6, 14.6, 32000, 1, 2.0),
    ("504641", "ambience/underwater.ogg", 0.5, 44.0, 32000, 2, 4.0),
]

# One-shots: source id, output, start, end. All mono at 44.1 kHz.
SHOTS = [
    ("462462", "sfx/gull_1.ogg", 3.25, 4.75),
    ("462462", "sfx/gull_2.ogg", 5.40, 6.70),
    ("462462", "sfx/gull_3.ogg", 7.80, 10.35),
    ("462462", "sfx/gull_4.ogg", 36.45, 38.95),
    ("462462", "sfx/gull_5.ogg", 0.00, 1.30),
    ("50623", "sfx/splash_1.ogg", 0.05, 1.00),
    ("50623", "sfx/splash_2.ogg", 1.60, 3.00),
    ("50623", "sfx/splash_3.ogg", 4.15, 5.20),
    ("50623", "sfx/splash_4.ogg", 5.35, 6.00),
    ("50623", "sfx/splash_5.ogg", 7.15, 8.10),
    ("50623", "sfx/splash_6.ogg", 8.62, 9.80),
    ("50623", "sfx/splash_7.ogg", 9.95, 11.50),
    ("50623", "sfx/splash_8.ogg", 11.98, 13.90),
    ("50623", "sfx/splash_9.ogg", 13.92, 15.00),
    ("19295", "sfx/wings_1.ogg", 2.85, 5.90),
    ("19295", "sfx/wings_2.ogg", 5.95, 7.80),
    ("659001", "sfx/wave_crash_1.ogg", 14.7, 18.5),
    ("659001", "sfx/wave_crash_2.ogg", 38.0, 41.5),
    ("659001", "sfx/wave_crash_3.ogg", 61.3, 64.5),
    ("659001", "sfx/wave_crash_4.ogg", 72.9, 76.0),
    ("352356", "sfx/swash_1.ogg", 41.1, 43.8),
    ("352356", "sfx/swash_2.ogg", 50.1, 52.6),
    ("352356", "sfx/swash_3.ogg", 136.5, 139.0),
    ("352356", "sfx/swash_4.ogg", 151.0, 154.2),
    ("352356", "sfx/swash_5.ogg", 113.2, 115.9),
]

# Music: file name, output, sample rate, fade-in. Both are played on a loop.
# Underwater Theme II is made to loop seamlessly, so it is used whole, untouched.
MUSIC = [
    ("first_light_particles_0.wav", "music/first_light_particles.ogg", 48000, 0.01),
    ("Underwater Theme II.wav", "music/underwater_theme_ii.ogg", 44100, 0.0),
]

SHOT_RATE = 44100


def find(folder: pathlib.Path, source: str) -> pathlib.Path:
    if (folder / source).is_file():
        return folder / source
    matches = sorted(p for p in folder.iterdir() if p.name.startswith(source + "__") or p.name.startswith(source + "."))
    if not matches:
        sys.exit(f"missing: no file starting with {source}__ in {folder}")
    return matches[0]


def load(path: pathlib.Path, start: float, end: float | None, rate: int, channels: int) -> np.ndarray:
    data, source_rate = sf.read(str(path), always_2d=True, dtype="float32")
    a = int(start * source_rate)
    b = len(data) if end is None else min(len(data), int(end * source_rate))
    data = data[a:b]
    if channels == 1:
        data = data.mean(axis=1, keepdims=True)
    elif data.shape[1] == 1:
        data = np.repeat(data, 2, axis=1)
    else:
        data = data[:, :2]
    if source_rate != rate:
        data = resample(data, source_rate, rate)
    return data


def resample(data: np.ndarray, source_rate: int, rate: int) -> np.ndarray:
    """Band-limited resampling: low-pass below the new Nyquist, then interpolate."""
    if rate < source_rate:
        cutoff = 0.45 * rate / source_rate
        taps = 63
        n = np.arange(taps) - (taps - 1) / 2
        kernel = np.sinc(2 * cutoff * n) * np.hanning(taps)
        kernel /= kernel.sum()
        data = np.stack([np.convolve(data[:, c], kernel, mode="same") for c in range(data.shape[1])], axis=1)
    length = int(len(data) * rate / source_rate)
    old = np.arange(len(data)) / source_rate
    new = np.arange(length) / rate
    return np.stack([np.interp(new, old, data[:, c]) for c in range(data.shape[1])], axis=1).astype(np.float32)


def fade(data: np.ndarray, rate: int, fade_in: float, fade_out: float) -> np.ndarray:
    data = data.copy()
    n_in = int(fade_in * rate)
    n_out = int(fade_out * rate)
    if n_in:
        data[:n_in] *= np.linspace(0.0, 1.0, n_in)[:, None]
    if n_out:
        data[-n_out:] *= np.linspace(1.0, 0.0, n_out)[:, None] ** 2
    return data


def make_loop(data: np.ndarray, rate: int, crossfade: float) -> np.ndarray:
    """Folds the last [crossfade] seconds over the start with an equal-power fade."""
    n = int(crossfade * rate)
    body = data[:-n].copy()
    tail = data[-n:]
    t = np.linspace(0.0, 1.0, n)[:, None]
    body[:n] = body[:n] * np.sin(t * np.pi / 2) + tail * np.cos(t * np.pi / 2)
    return body


def normalise(data: np.ndarray, peak_db: float = -1.0, rms_db: float | None = None) -> np.ndarray:
    if rms_db is not None:
        rms = np.sqrt(np.mean(data ** 2)) + 1e-9
        data = data * (10 ** (rms_db / 20) / rms)
    peak = np.abs(data).max() + 1e-9
    limit = 10 ** (peak_db / 20)
    if peak > limit:
        data = data * (limit / peak)
    return data


def write(data: np.ndarray, rate: int, name: str, quality: float) -> None:
    out = AUDIO / name
    out.parent.mkdir(parents=True, exist_ok=True)
    # libsndfile's compression level is the inverse of Vorbis quality. Writing
    # a long recording in one call can crash its Vorbis encoder; go in blocks.
    with sf.SoundFile(str(out), "w", rate, data.shape[1], format="OGG", subtype="VORBIS",
                      compression_level=1.0 - quality) as f:
        for at in range(0, len(data), 16384):
            f.write(np.ascontiguousarray(data[at:at + 16384]))
    print(f"{name}: {len(data) / rate:5.1f} s, {out.stat().st_size // 1024} KB")


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    folder = pathlib.Path(sys.argv[1]).expanduser()
    for source, name, start, end, rate, channels, crossfade in LOOPS:
        data = load(find(folder, source), start, end + crossfade, rate, channels)
        write(normalise(make_loop(data, rate, crossfade), rms_db=-20.0), rate, name, 0.35)
    for source, name, start, end in SHOTS:
        data = load(find(folder, source), start, end, SHOT_RATE, 1)
        write(normalise(fade(data, SHOT_RATE, 0.01, min(0.25, (end - start) * 0.3))), SHOT_RATE, name, 0.4)
    for file, name, rate, fade_in in MUSIC:
        data = load(find(folder, file), 0.0, None, rate, 2)
        write(normalise(fade(data, rate, fade_in, 0.0), peak_db=-1.0, rms_db=-22.0), rate, name, 0.3)


if __name__ == "__main__":
    main()
