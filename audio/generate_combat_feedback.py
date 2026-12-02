"""Synthesize Angleline's hit cues and hard-floor boot sounds from scratch."""

import math
import random
import struct
import wave
from pathlib import Path


RATE = 48_000
OUTPUT = Path(__file__).resolve().parent


def pulse(time, decay, attack):
    if time <= 0.0:
        return 0.0
    return -math.expm1(-time / attack) * math.exp(-time / decay)


def hit(name, head):
    duration = 0.185 if head else 0.105
    rng = random.Random(687 if head else 191)
    partials = (
        [(1490, 0.52, 0.028), (2437, 0.28, 0.045), (3819, 0.17, 0.024)]
        if head else [(690, 0.56, 0.013), (1120, 0.22, 0.009)]
    )
    dry = []
    previous = 0.0
    for index in range(round(duration * RATE)):
        time = index / RATE
        noise = rng.uniform(-1, 1)
        click = (noise - previous) * pulse(time, 0.004, 0.00035)
        previous = noise
        ring = sum(
            gain * math.sin(math.tau * hz * time) * pulse(time, decay, 0.0007)
            for hz, gain, decay in partials
        )
        dry.append(ring + 0.22 * click)
    write_stereo(name, dry, 0.36 if head else 0.30)


def boot(name, seed, landing=False):
    rng = random.Random(seed)
    duration = 0.29 if landing else 0.17
    # Heel strike, sole flex and a delayed toe tap. Each stride varies its
    # resonances and contact timing while retaining the same floor material.
    toe_time = rng.uniform(0.020, 0.043)
    base_hz = rng.uniform(58, 70) if landing else rng.uniform(91, 119)
    dry = []
    low_noise = mid_noise = 0.0
    for index in range(round(duration * RATE)):
        time = index / RATE
        white = rng.uniform(-1, 1)
        low_noise += 0.033 * (white - low_noise)
        mid_noise += 0.35 * (white - mid_noise)
        phase = base_hz * time + 1.5 * -math.expm1(-time / 0.019)
        heel = math.sin(math.tau * phase) + 1.8 * low_noise
        heel *= pulse(time, 0.046 if landing else 0.024, 0.002)
        crunch = (mid_noise - low_noise) * (
            pulse(time, 0.010, 0.0008) + 0.68 * pulse(time - toe_time, 0.016, 0.002)
        )
        toe = math.sin(math.tau * (base_hz * 1.63) * (time - toe_time))
        dry.append(heel + 0.75 * crunch + 0.26 * toe * pulse(time - toe_time, 0.021, 0.0018))
    write_stereo(name, dry, 0.48 if landing else 0.38)


def write_stereo(name, dry, peak):
    # Keep the direct sound centered for 3D positioning. Two short, quiet
    # early reflections give the stereo cue some width even over headphones.
    channels = []
    fade = round(0.012 * RATE)
    for delay, reflection in [(113, 0.12), (173, 0.095)]:
        channel = []
        for index, direct in enumerate(dry):
            value = direct + (reflection * dry[index - delay] if index >= delay else 0.0)
            end = min(1.0, (len(dry) - 1 - index) / fade)
            channel.append(value * math.sin(0.5 * math.pi * end) ** 2)
        channels.append(channel)
    scale = peak * 32_767 / max(abs(value) for channel in channels for value in channel)
    pcm = bytearray()
    for left, right in zip(*channels):
        pcm.extend(struct.pack("<hh", round(left * scale), round(right * scale)))
    with wave.open(str(OUTPUT / f"{name}.wav"), "wb") as output:
        output.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(pcm)
    print(f"{name}.wav  {len(dry) / RATE:.3f} s  peak {20 * math.log10(peak):.1f} dBFS")


if __name__ == "__main__":
    hit("hit_body", head=False)
    hit("hit_head", head=True)
    for step in range(1, 5):
        boot(f"step_{step:02}", 530 + step)
    boot("land_01", 431, landing=True)
