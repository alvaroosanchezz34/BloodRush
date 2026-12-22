#!/usr/bin/env python3
"""Makes every sound of the game from scratch: assets/sounds/*.ogg

They are synthesized here from simple waves and noise: there are no samples or recordings of
anybody. The result is always the same; it only has to be run again after changing this file.

Needs Python 3 with numpy, and ffmpeg.
    python3 scripts/make-sounds.py            all of them
    python3 scripts/make-sounds.py Eat Music  only these
"""

import pathlib
import subprocess
import sys

import numpy as np

RATE = 44100
FOLDER = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sounds"

# Building blocks -----------------------------------------------------------------


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def glide(start, end, t, speed):
    """Frequencies (Hz) that go from `start` to `end`; faster with a higher `speed`."""
    return end + (start - end) * np.exp(-t * speed)


def tone(frequency, t):
    """A sine wave whose frequency can change with time."""
    return np.sin(2 * np.pi * np.cumsum(np.broadcast_to(frequency, t.shape)) / RATE)


def fade(t, attack, decay):
    """Goes up in `attack` seconds and then down, to a third every `decay` seconds."""
    return np.minimum(t / attack, 1) * np.exp(-np.maximum(t - attack, 0) / decay)


def hiss(count, low, high, seed):
    """Noise between two frequencies. It repeats itself without any jump."""
    random = np.random.default_rng(seed)
    frequencies = np.fft.rfftfreq(count, 1 / RATE)
    shape = 1 / (1 + (low / np.maximum(frequencies, 1)) ** 4) / (1 + (frequencies / high) ** 4)
    phases = np.exp(2j * np.pi * random.random(frequencies.size))
    noise = np.fft.irfft(shape * phases / np.sqrt(np.maximum(frequencies, 20)), count)
    return noise / np.sqrt(np.mean(noise**2))


def echo(sound, seconds, amount, seed):
    """Adds the reverberation of a soft room, which makes the sound longer."""
    t = clock(seconds)
    room = hiss(t.size, 250, 4500, seed) * np.exp(-6 * t / seconds)
    room /= np.sqrt(np.sum(room**2))
    size = sound.size + t.size
    wet = np.fft.irfft(np.fft.rfft(sound, size) * np.fft.rfft(room, size), size)
    wet[: sound.size] += sound / max(amount, 1e-6)
    return wet * amount


def join(*parts):
    """Mixes sounds that start at different times: (second, sound)."""
    size = max(round(at * RATE) + sound.size for at, sound in parts)
    mix = np.zeros(size)
    for at, sound in parts:
        first = round(at * RATE)
        mix[first : first + sound.size] += sound
    return mix


def note(number):
    """Frequency of a note; 69 is the A of 440 Hz and each unit is a semitone."""
    return 440 * 2 ** ((number - 69) / 12)


def bubble(start, end, seconds, speed=30.0):
    """The sound of the cells: a drop that changes its pitch while it fades."""
    t = clock(seconds)
    frequency = glide(start, end, t, speed)
    body = tone(frequency, t) + 0.25 * tone(2 * frequency, t)
    return body * fade(t, 0.004, seconds / 5)


def bell(number, seconds, brightness=1.0):
    """A glass bell, for the good news."""
    t, frequency = clock(seconds), note(number)
    wobble = brightness * 1.4 * np.sin(2 * np.pi * 3.5 * frequency * t) * np.exp(-t * 9 / seconds)
    body = np.sin(2 * np.pi * frequency * t + wobble)
    body += 0.35 * np.sin(2 * np.pi * 2.003 * frequency * t) * np.exp(-t * 7 / seconds)
    return body * fade(t, 0.003, seconds / 4.5)


def horn(number, seconds):
    """A soft horn, which gets brighter while it grows."""
    t = clock(seconds)
    swell = np.minimum(t / 0.08, 1) * np.minimum((seconds - t) / (0.45 * seconds), 1)
    return sum(np.sin(2 * np.pi * k * note(number) * t) * swell / k ** (3 - 1.3 * swell) for k in range(1, 9))


# Effects -------------------------------------------------------------------------


def eat():
    return bubble(560, 980, 0.11, 42)


def absorb():
    t = clock(0.3)
    slurp = hiss(t.size, 300, 1500, 1) * fade(t, 0.03, 0.05) * 0.25
    return echo(
        join((0, bubble(620, 170, 0.34, 16)), (0, slurp), (0.13, 0.8 * bubble(150, 360, 0.24, 18))), 0.5, 0.25, 2
    )


def lost():
    t = clock(1.1)
    fall = tone(glide(330, 62, t, 3.2) * (1 + 0.02 * np.sin(2 * np.pi * 7 * t)), t) * fade(t, 0.008, 0.34)
    burst = hiss(t.size, 60, 900, 3) * fade(t, 0.004, 0.09) * 0.5
    return echo(np.tanh(1.6 * (fall + burst)), 1.1, 0.35, 4)


def split():
    t = clock(0.26)
    air = hiss(t.size, 700, 3800, 5) * fade(t, 0.05, 0.05) * 0.3
    return join((0, bubble(230, 760, 0.26, 13)), (0, air), (0.05, 0.5 * bubble(340, 900, 0.16, 16)))


def throw():
    t = clock(0.12)
    air = hiss(t.size, 900, 4200, 6) * fade(t, 0.008, 0.02) * 0.25
    return join((0, bubble(640, 300, 0.15, 30)), (0, air))


def join_cells():
    return echo(join((0, bubble(300, 440, 0.24, 14)), (0.06, 0.8 * bubble(450, 660, 0.26, 14))), 0.4, 0.2, 7)


def crystal():
    random = np.random.default_rng(8)
    t = clock(0.2)
    parts = [(0, hiss(t.size, 1800, 9000, 9) * fade(t, 0.001, 0.03) * 0.8)]
    for index in range(26):
        length = 0.15 + 0.55 * random.random()
        shard = clock(length)
        pitch = 1700 * 3.6 ** random.random()
        ping = np.sin(2 * np.pi * pitch * shard) * fade(shard, 0.001, length / 6)
        parts.append((0.22 * random.random() ** 2, ping * (0.18 + 0.2 * random.random())))
    return echo(join(*parts), 0.8, 0.3, 10)


def spawn():
    notes = [(0, 57), (0.09, 64), (0.18, 69)]
    drops = [(at, 0.8 * bubble(note(number) * 0.7, note(number), 0.4, 26)) for at, number in notes]
    return echo(join(*drops), 0.9, 0.35, 11)


def crown():
    notes = [(0, 69, 0.7), (0.11, 73, 0.75), (0.22, 76, 0.85), (0.36, 81, 1.0), (0.36, 76, 0.5), (0.36, 85, 0.35)]
    return echo(join(*[(at, volume * bell(number, 1.3)) for at, number, volume in notes]), 1.4, 0.35, 12)


def level():
    notes = [(0, 67, 0.8), (0.1, 74, 0.8), (0.24, 79, 1.0), (0.24, 83, 0.45), (0.24, 71, 0.5)]
    return echo(join(*[(at, volume * bell(number, 1.1, 0.6)) for at, number, volume in notes]), 1.1, 0.3, 13)


def round_starts():
    notes = [(0, 57, 0.3, 0.8), (0.26, 64, 1.0, 1.0), (0.26, 57, 1.0, 0.5)]
    return echo(join(*[(at, volume * horn(number, seconds)) for at, number, seconds, volume in notes]), 0.9, 0.3, 14)


def victory():
    melody = [(0, 62, 0.24), (0.15, 66, 0.24), (0.3, 69, 0.24)]
    horns = [(at, 1.4 * horn(number, seconds)) for at, number, seconds in melody]
    horns += [(0.45, 0.6 * horn(number, 1.3)) for number in (74, 69, 66)]
    sparks = [(0.5 + 0.09 * index, 0.28 * bell(number, 0.9, 0.6)) for index, number in enumerate((86, 90, 93, 98))]
    return echo(join(*horns, *sparks), 1.3, 0.32, 15)


def opens():
    """The lid of a chest: a knock and a breath of air that shines."""
    t = clock(0.18)
    knock = tone(glide(230, 88, t, 42), t) * fade(t, 0.002, 0.035)
    knock += hiss(t.size, 350, 2200, 16) * fade(t, 0.001, 0.012) * 0.4
    t = clock(0.5)
    air = hiss(t.size, 1500, 7500, 17) * fade(t, 0.12, 0.09) * 0.14
    shine = [(0.07 + 0.05 * index, 0.22 * bell(number, 0.6, 0.5)) for index, number in enumerate((81, 86, 90, 93))]
    return echo(join((0, knock), (0.03, air), *shine), 0.7, 0.3, 18)


def prize():
    return echo(join((0, 0.8 * bell(74, 0.5, 0.7)), (0.05, bell(81, 0.7, 0.6))), 0.5, 0.22, 19)


def click():
    t = clock(0.06)
    return (tone(glide(1500, 900, t, 70), t) + 0.3 * tone(np.full(t.size, 2600.0), t)) * fade(t, 0.002, 0.01)


# Loops ---------------------------------------------------------------------------


def whirlpool():
    """Water that turns. Everything in it repeats a whole number of times."""
    seconds = 8
    t = clock(seconds)
    sides = []
    for side in range(2):
        turn = 2 * np.pi * (t * 6 / seconds + side / 4)
        water = hiss(t.size, 120, 520, 20 + side) * (0.75 + 0.25 * np.sin(turn))
        foam = hiss(t.size, 900, 2600, 30 + side) * (0.5 + 0.5 * np.sin(turn + 1.2)) ** 2 * 0.22
        deep = np.sin(2 * np.pi * 55 * t) * (0.7 + 0.3 * np.sin(2 * np.pi * t * 3 / seconds)) * 0.5
        sides.append(water + foam + deep)
    return np.stack(sides)


def music():
    """A calm piece of 32 bars in D minor that grows, falls and starts again."""
    beat = 60 / 84
    size = round(32 * 4 * beat * RATE)
    layers = {name: np.zeros((2, size)) for name in ("pad", "bass", "arp", "lead", "drums")}
    random = np.random.default_rng(40)

    def put(layer, at, sound, pan=0.0):
        # What is left at the end goes on at the beginning, so it loops without any jump.
        places = (round(at * beat * RATE) + np.arange(sound.size)) % size
        angle = (pan + 1) * np.pi / 4
        np.add.at(layers[layer][0], places, sound * np.cos(angle) * np.sqrt(2))
        np.add.at(layers[layer][1], places, sound * np.sin(angle) * np.sqrt(2))

    chords = [  # two bars each: bass, chord and notes for the arpeggio
        (38, (50, 57, 60, 64, 65), (69, 72, 74, 77, 76, 74, 72, 69)),
        (34, (46, 53, 57, 62, 65), (70, 74, 77, 81, 77, 74, 72, 70)),
        (41, (53, 57, 60, 64, 67), (69, 72, 76, 79, 76, 72, 69, 67)),
        (36, (48, 55, 62, 64, 67), (67, 72, 74, 79, 76, 74, 72, 67)),
    ]

    for turn in range(16):
        bass, chord, arpeggio = chords[turn % 4]
        start, section = turn * 8, turn // 4  # beats; 4 sections of 8 bars

        t = clock(9.6 * beat)
        swell = np.minimum(t / (2.2 * beat), 1) ** 1.5 * np.minimum((t[-1] - t) / (2.4 * beat), 1) ** 1.5
        for index, number in enumerate(chord):
            for detune, pan in ((-0.05, -0.7), (0.0, 0.0), (0.06, 0.7)):
                frequency = note(number + detune)
                phase = 2 * np.pi * (frequency * t + random.random())
                breath = 1 + 0.35 * np.sin(2 * np.pi * t / (4 * beat) + index)
                voice = sum(np.sin(k * phase) / k ** (2.3 - 0.4 * breath) for k in range(1, 7))
                put("pad", start, voice * swell, pan)

        if section > 0:
            for at, length in ((0, 1.7), (2.5, 1.2), (4, 1.7), (6.5, 0.8), (7.25, 0.7)):
                t = clock(length * beat)
                low = np.tanh(1.5 * tone(glide(note(bass) * 1.5, note(bass), t, 60), t))
                put("bass", start + at, low * fade(t, 0.012, length * beat / 2.2))

        steps = {0: (0, 3, 6, 10, 13), 1: range(0, 16), 2: range(0, 16), 3: (0, 2, 3, 5, 6, 8, 10, 11, 13, 14)}
        for step in steps[section]:
            number = arpeggio[step % 8] + (12 if step >= 8 and step % 3 == 0 else 0)
            loudness = 0.55 + 0.25 * (step % 4 == 0) + 0.2 * random.random()
            for repeat, (delay, volume) in enumerate(((0, 1), (0.75, 0.32), (1.5, 0.12))):
                side = 0.5 if (step + repeat) % 2 else -0.5
                put("arp", start + step / 2 + delay, bell(number, 0.9, 0.35) * loudness * volume, side)

        if section == 2:
            for index in range(8):
                t = clock(0.22)
                put("drums", start + index, 1.5 * tone(glide(130, 46, t, 38), t) * fade(t, 0.003, 0.06))
                t = clock(0.09)
                tick = hiss(t.size, 5000, 11000, 50 + index) * fade(t, 0.004, 0.016)
                put("drums", start + index + 0.5, 0.35 * tick, 0.3)
                put("drums", start + index + 0.75, 0.16 * tick, -0.3)

    melody = [  # beat from the 17th bar, note and beats that it lasts
        (0, 77, 2), (2, 76, 1), (3, 74, 1), (4, 69, 3), (7, 72, 1), (8, 74, 2.5), (11, 77, 1), (12, 81, 3), (15, 79, 1),
        (16, 76, 2), (18, 79, 1), (19, 76, 1), (20, 72, 3), (24, 74, 1.5), (26, 76, 1), (27, 79, 1), (28, 76, 3.5),
    ]  # fmt: skip
    for at, number, length in melody:
        t = clock((length + 0.6) * beat)
        vibrato = 1 + 0.004 * np.sin(2 * np.pi * 5 * t) * np.minimum(t / 0.5, 1)
        voice = tone(note(number) * vibrato, t) + 0.18 * tone(2 * note(number) * vibrato, t)
        shape = np.minimum(t / 0.06, 1) * np.minimum((t[-1] - t) / (0.6 * beat), 1) * np.exp(-t / 2.5)
        put("lead", 64 + at, voice * shape, 0.1)

    volumes = {"pad": 0.30, "bass": 0.26, "arp": 0.24, "lead": 0.17, "drums": 0.20}
    dry = sum(volume * layers[name] / np.max(np.abs(layers[name])) for name, volume in volumes.items())
    wet = sum(layers[name] / np.max(np.abs(layers[name])) * send for name, send in (("pad", 0.2), ("arp", 0.3), ("lead", 0.3)))
    sides = []
    for side in range(2):
        t = clock(2.6)
        room = np.zeros(size)
        room[: t.size] = hiss(t.size, 250, 3800, 60 + side) * np.exp(-6 * t / 2.6)
        room /= np.sqrt(np.sum(room**2))
        sides.append(dry[side] + 0.45 * np.fft.irfft(np.fft.rfft(wet[side]) * np.fft.rfft(room), size))
    return np.stack(sides)


# Files ---------------------------------------------------------------------------

SOUNDS = {
    "Eat": eat,
    "Absorb": absorb,
    "Lost": lost,
    "Split": split,
    "Throw": throw,
    "Join": join_cells,
    "Crystal": crystal,
    "Spawn": spawn,
    "Crown": crown,
    "Level": level,
    "Round": round_starts,
    "Victory": victory,
    "Open": opens,
    "Prize": prize,
    "Click": click,
    "Whirlpool": whirlpool,
    "Music": music,
}
LOOPS = ("Whirlpool", "Music")


def finish(name, sound):
    """Trims the silence, avoids clicks at the end and sets the volume."""
    sound = np.atleast_2d(sound)
    sound = sound / np.max(np.abs(sound)) * 0.8
    if name not in LOOPS:
        heard = np.nonzero(np.max(np.abs(sound), axis=0) > 0.002)[0]
        sound = sound[:, : heard[-1] + 1].copy()
        end = min(round(0.02 * RATE), sound.shape[1])
        sound[:, -end:] *= np.linspace(1, 0, end)
    return sound


def save(name):
    sound = finish(name, SOUNDS[name]())
    path = FOLDER / f"{name}.ogg"
    command = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", str(sound.shape[0]), "-i", "-"]
    command += ["-c:a", "libvorbis", "-q:a", "5", "-fflags", "+bitexact", "-flags:a", "+bitexact", str(path)]
    subprocess.run(command, input=sound.T.astype("<f4").tobytes(), check=True)
    print(f"{name:10} {sound.shape[1] / RATE:6.2f} s  {path.stat().st_size / 1024:7.1f} KB")


if __name__ == "__main__":
    FOLDER.mkdir(parents=True, exist_ok=True)
    for wanted in sys.argv[1:] or SOUNDS:
        save(wanted)
