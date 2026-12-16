"""Synthesize Angleline's tactical hit cues and 5-surface physical boot foley.

No third-party samples are used. Every WAV is 48 kHz 16-bit stereo PCM built
from multi-layer physical DSP (damped body resonators, granular surface grit,
wooden cavity modes, thin-steel plate modes, and short indoor flutter) with a
dead-center mono direct transient for pinpoint 3D spatial localization.
"""

from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 48_000
OUTPUT = Path(__file__).resolve().parent


def bp_noise(rng: np.random.Generator, n: int, lo: float, hi: float, order: int = 3) -> np.ndarray:
    x = rng.standard_normal(n)
    hi = min(hi, RATE * 0.46)
    if lo <= 1.0:
        sos = signal.butter(order, hi, btype="lowpass", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    y = signal.sosfilt(sos, x)
    return y / max(float(np.std(y)), 1e-9)


def env_ad(t: np.ndarray, start: float, attack: float, decay: float) -> np.ndarray:
    u = np.maximum(t - start, 0.0)
    active = (t >= start).astype(np.float64)
    return active * (1.0 - np.exp(-u / max(attack, 1e-5))) * np.exp(-u / max(decay, 1e-5))


def modal_ping(t: np.ndarray, start: float, modes: list[tuple[float, float, float]], excite_noise: np.ndarray | None = None) -> np.ndarray:
    u = np.maximum(t - start, 0.0)
    active = (t >= start).astype(np.float64)
    out = np.zeros_like(t)
    for hz, amp, decay in modes:
        env = active * (1.0 - np.exp(-u / 0.0005)) * np.exp(-u / decay)
        if excite_noise is not None:
            # Excite a resonant bandpass filter around hz for natural non-synthetic ring.
            q = max(4.0, min(28.0, hz * decay * 0.45))
            b, a = signal.iirpeak(min(hz, RATE * 0.45), q, fs=RATE)
            res = signal.lfilter(b, a, excite_noise * env)
            res /= max(float(np.max(np.abs(res))), 1e-9)
            out += amp * res * np.exp(-u / (decay * 1.35))
        else:
            out += amp * np.sin(2.0 * np.pi * hz * u) * env
    return out


def granular_burst(
    rng: np.random.Generator,
    n: int,
    start: float,
    span: float,
    count: int,
    lo_hz: float,
    hi_hz: float,
) -> np.ndarray:
    """Stochastic micro-grain impacts for realistic sand, gravel, and stone grit."""
    impulses = np.zeros(n, dtype=np.float64)
    times = start + rng.gamma(1.6, span / 2.4, size=count)
    amps = rng.uniform(0.35, 1.0, size=count) * rng.choice([-1.0, 1.0], size=count)
    for tm, amp in zip(times, amps):
        idx = int(round(tm * RATE))
        if 0 <= idx < n:
            impulses[idx] += amp
    sos = signal.butter(3, [lo_hz, min(hi_hz, RATE * 0.46)], btype="bandpass", fs=RATE, output="sos")
    grains = signal.sosfilt(sos, impulses)
    peak = float(np.max(np.abs(grains)))
    return grains / max(peak, 1e-9)


def write_wav(name: str, stereo: np.ndarray, target_peak: float, rng: np.random.Generator) -> None:
    stereo = stereo.copy()
    stereo -= np.mean(stereo, axis=0, keepdims=True)
    fade_n = min(round(0.014 * RATE), stereo.shape[0] // 4)
    fade = np.cos(np.linspace(0.0, np.pi * 0.5, fade_n)) ** 2
    stereo[-fade_n:, :] *= fade[:, None]
    peak = float(np.max(np.abs(stereo)))
    stereo = stereo * (target_peak / max(peak, 1e-9))
    dither = rng.uniform(-0.5, 0.5, stereo.shape) / 32_768.0
    pcm = np.rint(np.clip(stereo + dither, -1.0, 1.0) * 32_767.0).astype("<i2")
    pcm[-2:, :] = 0
    path = OUTPUT / f"{name}.wav"
    wavfile.write(path, RATE, pcm)
    print(f"{path.name:<22s} {stereo.shape[0] / RATE:.3f}s  peak={20 * np.log10(np.max(np.abs(pcm)) / 32767.0):+.1f} dBFS")


def center_with_micro_air(dry: np.ndarray, air_l: np.ndarray, air_r: np.ndarray, air_gain: float = 0.08) -> np.ndarray:
    """Keep direct transient 100% centered (L==R) for pinpoint 3D azimuth accuracy."""
    return np.column_stack([dry + air_gain * air_l, dry + air_gain * air_r])


def synth_hit(name: str, head: bool) -> None:
    rng = np.random.default_rng(7687 if head else 7191)
    dur = 0.175 if head else 0.105
    n = round(dur * RATE)
    t = np.arange(n, dtype=np.float64) / RATE
    if head:
        # Iconic CS2 armored helmet "DINK!": razor-sharp impact crack + damped metallic shell ring + punch.
        crack = bp_noise(rng, n, 2400.0, 10500.0) * env_ad(t, 0.0, 0.00025, 0.0045)
        raw_excite = rng.standard_normal(n)
        dink_modes = [
            (1640.0, 0.46, 0.026),
            (2830.0, 0.36, 0.034),
            (4390.0, 0.22, 0.022),
            (6120.0, 0.12, 0.014),
        ]
        shell = modal_ping(t, 0.0, dink_modes) + 0.35 * modal_ping(t, 0.0, dink_modes, raw_excite)
        punch = bp_noise(rng, n, 110.0, 420.0) * env_ad(t, 0.0, 0.0005, 0.015)
        dry = 0.58 * crack + 0.72 * shell + 0.34 * punch
        dry = np.tanh(dry * 1.25) / np.tanh(1.25)
        air_l = np.roll(dry, 19) * 0.08
        air_r = np.roll(dry, 29) * 0.08
        air_l[:19] = 0.0
        air_r[:29] = 0.0
        write_wav(name, center_with_micro_air(dry, air_l, air_r, 1.0), 0.44, rng)
    else:
        # Tight tactical kevlar body impact thud.
        thump_f = 138.0 * np.exp(-t / 0.018) + 58.0
        thump = np.sin(2.0 * np.pi * np.cumsum(thump_f) / RATE) * env_ad(t, 0.0, 0.0006, 0.022)
        kevlar = bp_noise(rng, n, 380.0, 2200.0) * env_ad(t, 0.0, 0.0004, 0.011)
        snap = bp_noise(rng, n, 2000.0, 6200.0) * env_ad(t, 0.0, 0.00025, 0.004)
        dry = 0.62 * thump + 0.55 * kevlar + 0.22 * snap
        dry = np.tanh(dry * 1.2) / np.tanh(1.2)
        air_l = np.roll(dry, 13) * 0.05
        air_r = np.roll(dry, 21) * 0.05
        air_l[:13] = 0.0
        air_r[:21] = 0.0
        write_wav(name, center_with_micro_air(dry, air_l, air_r, 1.0), 0.34, rng)


def _single_boot(
    surface: str,
    rng: np.random.Generator,
    t: np.ndarray,
    start: float,
    heavy: float = 1.0,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Synthesize one physical combat-boot stride at time `start`."""
    n = t.size
    det = rng.uniform(0.93, 1.07)
    toe_dt = rng.uniform(0.024, 0.039) * (0.88 if heavy > 1.2 else 1.0)
    toe_t = start + toe_dt

    # Shared human gear / trouser micro-brush (gives life without muddying transient)
    cloth = bp_noise(rng, n, 950.0, 3400.0) * env_ad(t, start + 0.004, 0.006, 0.028) * 0.065

    if surface == "concrete":
        # CS2 / Valorant hard stone/concrete: crisp tactical high-mid boot snap (800-5500Hz) + tight controlled heel.
        heel_body = bp_noise(rng, n, 85.0, 210.0) * env_ad(t, start, 0.0009, 0.015 * heavy)
        sole_slap = bp_noise(rng, n, 520.0, 2650.0 * det) * env_ad(t, start, 0.00035, 0.0085)
        stone_tap = bp_noise(rng, n, 1950.0 * det, 6400.0) * env_ad(t, start, 0.00025, 0.0060)
        grit = granular_burst(rng, n, start + 0.001, 0.032, 26 if heavy < 1.2 else 46, 2600.0, 9400.0)
        toe_slap = bp_noise(rng, n, 850.0, 4200.0 * det) * env_ad(t, toe_t, 0.0005, 0.0095)
        toe_body = bp_noise(rng, n, 125.0, 320.0) * env_ad(t, toe_t, 0.0010, 0.011)
        dry = (
            0.28 * heel_body
            + 0.78 * sole_slap
            + 0.68 * stone_tap
            + 0.36 * grit
            + 0.44 * toe_slap
            + 0.14 * toe_body
            + cloth
        )
        air_l = granular_burst(rng, n, start + 0.004, 0.038, 10, 2800.0, 8600.0) * 0.10
        air_r = granular_burst(rng, n, start + 0.005, 0.038, 10, 2800.0, 8600.0) * 0.10
        return dry, air_l, air_r

    if surface == "sand":
        # Authentic CS2 Dust2 desert sand: dry granular quartz crunch + controlled soft heel sink.
        cushion = bp_noise(rng, n, 68.0, 175.0) * env_ad(t, start, 0.0016, 0.022 * heavy)
        sand_heel = granular_burst(rng, n, start, 0.044, 58 if heavy < 1.2 else 90, 1750.0, 9000.0)
        sand_bed = bp_noise(rng, n, 1450.0 * det, 6800.0) * env_ad(t, start + 0.0015, 0.003, 0.024)
        sand_toe = granular_burst(rng, n, toe_t, 0.040, 44 if heavy < 1.2 else 68, 2100.0, 9400.0)
        scuff = bp_noise(rng, n, 2600.0, 8200.0) * env_ad(t, toe_t + 0.003, 0.004, 0.022)
        dry = (
            0.22 * cushion
            + 0.84 * sand_heel
            + 0.42 * sand_bed
            + 0.56 * sand_toe
            + 0.30 * scuff
            + cloth
        )
        air_l = granular_burst(rng, n, start + 0.006, 0.050, 16, 2200.0, 8800.0) * 0.14
        air_r = granular_burst(rng, n, start + 0.007, 0.050, 16, 2200.0, 8800.0) * 0.14
        return dry, air_l, air_r

    if surface == "tunnel":
        # Dust2 Upper/Lower B Tunnels: hard crisp stone strike + tight enclosed tiled-corridor early slap.
        heel_body = bp_noise(rng, n, 78.0, 215.0) * env_ad(t, start, 0.0010, 0.020 * heavy)
        stone_crack = bp_noise(rng, n, 950.0 * det, 4800.0) * env_ad(t, start, 0.0003, 0.0075)
        grit = granular_burst(rng, n, start + 0.001, 0.028, 18, 2800.0, 8800.0)
        toe_tap = bp_noise(rng, n, 1100.0, 4600.0 * det) * env_ad(t, toe_t, 0.0005, 0.009)
        base = 0.46 * heel_body + 0.76 * stone_crack + 0.20 * grit + 0.38 * toe_tap + cloth
        # Short enclosed stone-tunnel reflections (7.5 ms, 14 ms, 23 ms, 35 ms)
        refl = np.zeros_like(base)
        for ms, gain in [(7.5, 0.22), (14.2, -0.15), (23.4, 0.11), (35.1, -0.07)]:
            sh = round(ms * 0.001 * RATE)
            if sh < n:
                refl[sh:] += gain * base[:-sh]
        sos = signal.butter(2, [340.0, 3600.0], btype="bandpass", fs=RATE, output="sos")
        refl = signal.sosfilt(sos, refl)
        dry = base + refl
        air_l = np.roll(refl, 23) * 0.25
        air_r = np.roll(refl, 37) * 0.25
        air_l[:23] = 0.0
        air_r[:37] = 0.0
        return dry, air_l, air_r

    if surface == "wood":
        # Dust2 Crates / Xbox / B-Window Scaffolding: dry hollow plywood knock (broad Q, no marimba tone!).
        hollow_lo = bp_noise(rng, n, 130.0 * det, 340.0 * det) * env_ad(t, start, 0.0008, 0.024 * heavy)
        hollow_mid = bp_noise(rng, n, 380.0 * det, 860.0 * det) * env_ad(t, start, 0.0005, 0.017)
        plank_click = bp_noise(rng, n, 1100.0, 4600.0) * env_ad(t, start, 0.0003, 0.0075)
        toe_knock = bp_noise(rng, n, 240.0 * det, 920.0 * det) * env_ad(t, toe_t, 0.0008, 0.015)
        toe_click = bp_noise(rng, n, 1400.0, 4800.0) * env_ad(t, toe_t, 0.0004, 0.008)
        creak = bp_noise(rng, n, 500.0, 1800.0) * env_ad(t, start + 0.004, 0.003, 0.020)
        dry = 0.68 * hollow_lo + 0.62 * hollow_mid + 0.58 * plank_click + 0.40 * toe_knock + 0.32 * toe_click + 0.18 * creak + cloth
        air_l = np.roll(hollow_mid, 17) * 0.08
        air_r = np.roll(hollow_mid, 27) * 0.08
        air_l[:17] = 0.0
        air_r[:27] = 0.0
        return dry, air_l, air_r

    # surface == "metal" (D/01 steel walkway & table, Range KZ platforms, Dust2 Blue Container & Cars)
    excite = rng.standard_normal(n)
    plate_modes = [
        (385.0 * det, 0.34, 0.028 * heavy),
        (795.0 * det, 0.44, 0.026),
        (1460.0 * det, 0.46, 0.024),
        (2640.0 * det, 0.38, 0.019),
        (4320.0 * det, 0.24, 0.014),
    ]
    clang = modal_ping(t, start, plate_modes, excite)
    toe_clang = modal_ping(t, toe_t, [(920.0 * det, 0.32, 0.018), (2350.0 * det, 0.28, 0.014)], excite)
    boot_clack = bp_noise(rng, n, 1400.0, 7600.0) * env_ad(t, start, 0.00025, 0.0070)
    sub_thud = bp_noise(rng, n, 90.0, 240.0) * env_ad(t, start, 0.0009, 0.016 * heavy)
    dry = 0.84 * clang + 0.62 * boot_clack + 0.22 * sub_thud + 0.40 * toe_clang + cloth
    air_l = np.roll(clang, 19) * 0.09
    air_r = np.roll(clang, 31) * 0.09
    air_l[:19] = 0.0
    air_r[:31] = 0.0
    return dry, air_l, air_r


def synth_boot(name: str, surface: str, seed: int, landing: bool = False) -> None:
    rng = np.random.default_rng(seed)
    dur = 0.28 if landing else 0.18
    n = round(dur * RATE)
    t = np.arange(n, dtype=np.float64) / RATE
    if landing:
        # Realistic two-boot landing: primary foot impact (0ms) + rapid secondary plant (20ms) + knee compression.
        d1, l1, r1 = _single_boot(surface, rng, t, 0.0, heavy=1.55)
        d2, l2, r2 = _single_boot(surface, rng, t, 0.021 + rng.uniform(-0.003, 0.004), heavy=1.15)
        knee = bp_noise(rng, n, 65.0, 175.0) * env_ad(t, 0.0, 0.0016, 0.028)
        dry = d1 + 0.62 * d2 + 0.24 * knee
        air_l = l1 + 0.62 * l2
        air_r = r1 + 0.62 * r2
        target = 0.56
    else:
        dry, air_l, air_r = _single_boot(surface, rng, t, 0.0, heavy=1.0)
        target = 0.44
    dry = np.tanh(dry * 1.18) / np.tanh(1.18)
    write_wav(name, center_with_micro_air(dry, air_l, air_r, 1.0), target, rng)


def main() -> None:
    synth_hit("hit_body", head=False)
    synth_hit("hit_head", head=True)
    # Default concrete bank keeps canonical filenames for backward compatibility with existing tests.
    for i in range(1, 5):
        synth_boot(f"step_{i:02d}", "concrete", 5100 + i * 37, landing=False)
    synth_boot("land_01", "concrete", 5431, landing=True)
    # Additional 4 physical surfaces (Dust2 sand, B Tunnels, hollow wood crates/scaff, steel/metal).
    surfaces = [
        ("sand", 6100),
        ("tunnel", 6400),
        ("wood", 6700),
        ("metal", 7000),
    ]
    for surf, base_seed in surfaces:
        for i in range(1, 5):
            synth_boot(f"step_{surf}_{i:02d}", surf, base_seed + i * 41, landing=False)
        synth_boot(f"land_{surf}_01", surf, base_seed + 313, landing=True)


if __name__ == "__main__":
    main()
