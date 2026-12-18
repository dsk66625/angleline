"""Render the grenade and bomb cues. Run: python -B audio/generate_utility.py

Only synthesized signals are used. World cues keep centered transients so
Godot can pan the attack. Brief, quiet stereo reflections follow the blasts.
"""

from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

from generate_combat_feedback import RATE, bp_noise, env_ad, granular_burst, modal_ping


def seconds(duration):
    return np.arange(round(duration * RATE)) / RATE


def sweep(t, high, low, glide):
    # Integrated frequency: the tail settles at low and never reverses phase.
    return np.sin(2 * np.pi * (low * t + (high - low) * glide * (1 - np.exp(-t / glide))))


def save(name, dry, peak, reflections=()):
    highpass = signal.butter(2, 28, "highpass", fs=RATE, output="sos")
    dry = signal.sosfilt(highpass, dry)
    stereo = np.column_stack((dry, dry))
    for left, right, gain in reflections:
        for channel, delay in enumerate((left, right)):
            offset = round(delay * RATE)
            stereo[offset:, channel] += gain * dry[:-offset]

    # Suppress discontinuities at the mixer boundary. The final frame is
    # exactly silent even for the electronic tones with very short release.
    stereo[:6] *= np.linspace(0, 1, 6)[:, None]
    fade = min(round(.045 * RATE), len(stereo) // 5)
    stereo[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade))[:, None] ** 2
    stereo *= peak / np.max(np.abs(stereo))
    pcm = np.rint(stereo * 32767).astype("<i2")
    path = Path(__file__).with_name(f"util_{name}.wav")
    wavfile.write(path, RATE, pcm)
    rms = np.sqrt(np.mean(stereo[:round(.120 * RATE)] ** 2))
    print(f"{name:<12} {len(stereo) / RATE:.3f}s  peak={20*np.log10(peak):.1f}  rms120={20*np.log10(rms):.1f} dBFS")


def flash():
    rng = np.random.default_rng(4101)
    t = seconds(.55)
    # A compact, bright crack and a quick air-pressure thump. Faster and
    # lighter than the low, sustained C4 detonation.
    crack = bp_noise(rng, len(t), 2200, 10700) * env_ad(t, 0, .00012, .0085)
    report = bp_noise(rng, len(t), 420, 4100) * env_ad(t, .0004, .00055, .031)
    thud = sweep(t, 312, 117, .012) * env_ad(t, 0, .00035, .029)
    air = bp_noise(rng, len(t), 320, 4900) * env_ad(t, .008, .021, .102)
    dry = np.tanh(.86 * crack + .82 * report + .78 * thud + .25 * air)
    save("flash_bang", dry, .64, [(.019, .020, .19), (.054, .051, -.12), (.105, .107, .07)])

    # Local-only flash afterimage: a faint drifting pitch dissolves into
    # filtered air. No sustained 4 kHz pure tone or rapid beating.
    t = seconds(1.08)
    ring = sweep(t, 2630, 2320, .30) * env_ad(t, .026, .034, .227)
    haze = bp_noise(rng, len(t), 1750, 2970) * env_ad(t, .015, .041, .240)
    wash = bp_noise(rng, len(t), 310, 980) * env_ad(t, .020, .051, .280)
    save("flash_ring", ring + .26 * haze + .25 * wash, .074)


def canister():
    rng = np.random.default_rng(6311)
    t = seconds(.14)
    # The casing contacts first, then the spoon chatters against the shell.
    shell = [(527, .42, .022), (1157, .46, .024), (1841, .37, .018), (3289, .23, .013)]
    hit = bp_noise(rng, len(t), 420, 8350) * env_ad(t, 0, .00012, .0031)
    rattle = bp_noise(rng, len(t), 1600, 7350) * env_ad(t, .013, .0003, .005)
    body = bp_noise(rng, len(t), 160, 475) * env_ad(t, 0, .0004, .011)
    dry = modal_ping(t, 0, shell) + .28 * modal_ping(t, .013, shell)
    save("nade_bounce", np.tanh(.74 * hit + .33 * rattle + .47 * body + dry), .416)

    rng = np.random.default_rng(5207)
    t = seconds(1.25)
    # Vent cap opens, hot gas jets out, and the hiss loses brightness as
    # the cloud blooms. Slow fluctuations break up the steady noise.
    pop = sweep(t, 277, 118, .007) * env_ad(t, 0, .0008, .016)
    cap = bp_noise(rng, len(t), 850, 5300) * env_ad(t, 0, .00015, .0053)
    breath = bp_noise(rng, len(t), 330, 1670) * env_ad(t, .003, .034, .35)
    jet = bp_noise(rng, len(t), 1800, 6900) * env_ad(t, .005, .016, .18)
    flutter = np.interp(t, np.linspace(0, t[-1], 42), rng.uniform(.67, 1.21, 42))
    dry = .95 * pop + .60 * cap + flutter * (.24 * breath + .26 * jet)
    save("smoke_pop", np.tanh(dry), .50)


def piezo(t, start, hz, duration):
    """Rounded attack and release plus a weak lower octave for wall filtering."""
    u = np.maximum(t - start, 0)
    attack = np.minimum(u / .004, 1)
    release = np.clip((duration - u) / .016, 0, 1)
    env = np.sin(attack * np.pi / 2) ** 2 * np.sin(release * np.pi / 2) ** 2
    phase = 2 * np.pi * hz * u
    return (np.sin(phase) + .23 * np.sin(.5 * phase) + .09 * np.sin(2 * phase)) * env


def bomb_controls():
    # A single pulse fits the fastest (140 ms) fuse cadence with a clear gap.
    t = seconds(.085)
    save("c4_beep", piezo(t, 0, 1850, .078), .226)

    # Start planting: a padded case knock and two ascending keypad pips.
    rng = np.random.default_rng(7685)
    t = seconds(.24)
    case = bp_noise(rng, len(t), 155, 680) * env_ad(t, 0, .0008, .018)
    keys = piezo(t, .016, 1160, .060) + piezo(t, .115, 1548, .067)
    for start in (.007, .106):
        case += .63 * bp_noise(rng, len(t), 1200, 5450) * env_ad(t, start, .0003, .006)
    save("c4_plant", np.tanh(.51 * case + .68 * keys), .377)

    # Start defusing: a tool latch slides and closes. The completion tone
    # uses a falling interval so an interrupted attempt sounds different.
    t = seconds(.18)
    slide = bp_noise(rng, len(t), 550, 3200) * env_ad(t, 0, .008, .034)
    tool = .34 * slide
    for start, strength in ((0, .74), (.077, 1), (.088, .39)):
        snap = bp_noise(rng, len(t), 1330, 8050) * env_ad(t, start, .0002, .005)
        latch = modal_ping(t, start, [(885, .51, .017), (2140, .39, .012), (3011, .26, .011)])
        tool += strength * (.60 * snap + latch)
    save("c4_defuse", np.tanh(tool), .439)
    t = seconds(.28)
    save("c4_defused", piezo(t, 0, 1320, .083) + .88 * piezo(t, .106, 880, .148), .244)


def explosion():
    rng = np.random.default_rng(9001)
    t = seconds(1.75)
    shock = bp_noise(rng, len(t), 900, 7600) * env_ad(t, 0, .00019, .017)
    front = sweep(t, 133, 45, .059) * env_ad(t, 0, .0018, .122)
    roar = bp_noise(rng, len(t), 125, 790) * env_ad(t, .002, .0019, .139)
    rumble = bp_noise(rng, len(t), 45, 160) * env_ad(t, .038, .036, .34)
    # Staggered debris and a low pressure tail instead of sustained white noise.
    grit = granular_burst(rng, len(t), .044, .36, 234, 810, 5440)
    dust = bp_noise(rng, len(t), 175, 1620) * env_ad(t, .04, .047, .255)
    dry = np.tanh(.8 * shock + 1.04 * front + .77 * roar + .50 * rumble + .32 * grit + .26 * dust)
    save("c4_explode", dry, .78, [(.048, .050, .22), (.130, .126, -.14), (.223, .226, .087)])


if __name__ == "__main__":
    flash()
    canister()
    bomb_controls()
    explosion()
