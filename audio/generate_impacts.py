"""Offline, original material strikes and short passing-projectile cues."""

import numpy as np
from scipy import signal

from generate_combat_feedback import RATE, bp_noise, env_ad, granular_burst, modal_ping, write_wav


def render(kind, variant):
    seed = ("stone", "wood", "metal", "sand", "plate", "pass").index(kind)
    rng = np.random.default_rng(50631 + seed * 91 + variant)
    duration = .34 if kind == "plate" else (.105 if kind == "pass" else .18)
    n = round(RATE * duration)
    t = np.arange(n) / RATE
    pitch = rng.uniform(.95, 1.05)

    def noise(lo, hi):
        return bp_noise(rng, n, lo * pitch, hi * pitch)

    def ring(modes):
        shifted = [(freq * pitch, level, decay) for freq, level, decay in modes]
        return modal_ping(t, .001, shifted, noise(150, 9900))

    snap = noise(1150, 9200) * env_ad(t, .0003, .00014, .0045)
    peak = .42
    if kind == "pass":
        # A short pressure front, then band-limited air turbulence moving down in pitch.
        u = t - .018
        front = (u / .00018) * np.exp(-.5 * (u / .00018) ** 2)
        a = np.clip((u + .01) / .04, 0, 1)
        trail = (1 - a) * noise(2800, 6500) + a * noise(720, 2400)
        dry = front + .38 * trail * np.exp(-abs(u) / .013)
        dry += noise(2100, 10200) * env_ad(t, .018, .0002, .0025) * .74
        peak = .35
    elif kind in ("metal", "plate"):
        # A thin, freely suspended target rings longer than bolted steel cover.
        decay = 2.4 if kind == "plate" else 1
        dry = snap * .67 + ring([(660, .38, .027 * decay), (1380, .55, .044 * decay),
                                 (2750, .41, .032 * decay), (4960, .17, .014)])
        if kind == "plate":
            dry += ring([(920, .42, .081), (3240, .30, .056)])
            peak = .48
    elif kind == "wood":
        dry = snap * .58 + ring([(226, .48, .024), (408, .65, .022), (930, .27, .018)])
        dry += .35 * granular_burst(rng, n, .004, .024, 23, 1030, 5200)
    elif kind == "sand":
        dry = noise(180, 850) * env_ad(t, 0, .0008, .016)
        dry += noise(1660, 6900) * env_ad(t, .002, .003, .023) * .42
        dry += .3 * granular_burst(rng, n, .005, .05, 110, 2300, 9600)
        peak = .31
    else:
        dry = snap + .59 * noise(350, 2010) * env_ad(t, 0, .00042, .012)
        dry += .54 * granular_burst(rng, n, .004, .037, 48, 2000, 9300)
    dry = signal.sosfilt(signal.butter(2, 95, "highpass", fs=RATE, output="sos"), np.tanh(dry))
    write_wav(f"impact_{kind}_{variant}", np.column_stack((dry, dry)), peak, rng)


if __name__ == "__main__":
    for material in ("stone", "wood", "metal", "sand", "plate", "pass"):
        for take in (1, 2):
            render(material, take)
