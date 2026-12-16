"""Synthesize Angleline's CS2-inspired Karambit & tactical melee foley bank.

Zero pure sine-wave whistles: air swings use time-varying resonant State-Variable
Filter (SVF) aerodynamic vortex sweeps + high-velocity blade-edge air shear +
wrist/glove snap; steel draw & wall impacts excite genuine inharmonic forged-steel
blade modes for crisp, realistic, tactile melee feedback.
"""

from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 48_000
OUTPUT = Path(__file__).resolve().parent


def filt_noise(rng: np.random.Generator, n: int, lo: float, hi: float, order: int = 3) -> np.ndarray:
    x = rng.standard_normal(n)
    hi = min(hi, RATE * 0.47)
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


def swept_svf_bandpass(x: np.ndarray, freq_curve: np.ndarray, q: float = 2.4) -> np.ndarray:
    """True time-varying Chamberlin/TPT State-Variable bandpass filter for natural blade whoosh."""
    n = x.size
    out = np.zeros(n, dtype=np.float64)
    g_arr = np.tan(np.pi * np.clip(freq_curve, 60.0, RATE * 0.42) / RATE)
    k = 1.0 / max(q, 0.5)
    ic1 = 0.0
    ic2 = 0.0
    for i in range(n):
        g = g_arr[i]
        a1 = 1.0 / (1.0 + g * (g + k))
        a2 = g * a1
        a3 = g * a2
        v3 = x[i] - ic2
        v1 = a1 * ic1 + a2 * v3
        v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2.0 * v1 - ic1
        ic2 = 2.0 * v2 - ic2
        out[i] = v1
    return out / max(float(np.std(out)), 1e-9)


def forged_blade_ring(t: np.ndarray, rng: np.random.Generator, start: float, modes: list[tuple[float, float, float]]) -> np.ndarray:
    """Excite forged-steel inharmonic partials using filtered micro-impulses (not raw sine beeps)."""
    u = np.maximum(t - start, 0.0)
    active = (t >= start).astype(np.float64)
    excite = rng.standard_normal(t.size)
    out = np.zeros_like(t)
    for hz, amp, decay in modes:
        env = active * (1.0 - np.exp(-u / 0.0004)) * np.exp(-u / decay)
        q = max(10.0, min(42.0, hz * decay * 0.55))
        b, a = signal.iirpeak(min(hz, RATE * 0.46), q, fs=RATE)
        res = signal.lfilter(b, a, excite * env)
        res /= max(float(np.max(np.abs(res))), 1e-9)
        out += amp * res * np.exp(-u / (decay * 1.4))
    return out


def write_wav(name: str, stereo: np.ndarray, target_peak: float, rng: np.random.Generator) -> None:
    n = stereo.shape[0]
    stereo = stereo.copy()
    stereo -= np.mean(stereo, axis=0, keepdims=True)
    fade_n = min(round(0.016 * RATE), n // 4)
    fade = np.cos(np.linspace(0.0, np.pi * 0.5, fade_n)) ** 2
    stereo[-fade_n:, :] *= fade[:, None]
    peak = float(np.max(np.abs(stereo)))
    stereo = stereo * (target_peak / max(peak, 1e-9))
    dither = rng.uniform(-0.5, 0.5, stereo.shape) / 32_768.0
    pcm = np.rint(np.clip(stereo + dither, -1.0, 1.0) * 32_767.0).astype("<i2")
    pcm[-2:, :] = 0
    path = OUTPUT / f"{name}.wav"
    wavfile.write(path, RATE, pcm)
    print(f"{path.name:<24s} {n / RATE:.3f}s  peak={20 * np.log10(np.max(np.abs(pcm)) / 32767.0):+.1f} dBFS")


def synth_slash(name: str, seed: int, dur: float, f_hi: float, f_lo: float, edge_hi: float, pan_dir: float, heavy: bool = False) -> None:
    rng = np.random.default_rng(seed)
    n = round(dur * RATE)
    t = np.arange(n, dtype=np.float64) / RATE
    u = t / dur

    # Sharp whip-peak envelope: crisp fast wrist snap -> peak blade velocity at u=0.25 -> clean airy decay.
    peak_u = 0.24 if not heavy else 0.28
    rise = np.power(np.clip(u / peak_u, 0.0, 1.0), 1.6)
    fall = np.exp(-np.maximum(u - peak_u, 0.0) * (6.8 if not heavy else 5.4))
    vel_env = rise * fall
    vel_env /= max(float(np.max(vel_env)), 1e-9)

    # 1. Primary aerodynamic blade vortex (swept SVF bandpass on white noise)
    f_main = f_hi * np.power(f_lo / f_hi, np.power(u, 0.68))
    vortex_main = swept_svf_bandpass(rng.standard_normal(n), f_main, q=2.5 if not heavy else 2.1) * vel_env

    # 2. Secondary curved-blade edge air-shear (fast razor hiss right at peak swing speed)
    edge_env = np.exp(-((u - peak_u) / (0.11 if not heavy else 0.14)) ** 2)
    f_edge = edge_hi * np.power(0.50, u)
    blade_shear = swept_svf_bandpass(rng.standard_normal(n), f_edge, q=3.4) * edge_env

    # 3. Glove / wrist snap initiation (tactile crisp start)
    wrist = filt_noise(rng, n, 420.0, 2200.0) * env_ad(t, 0.002, 0.002, 0.014)

    # 4. Arm-momentum air displacement (heavier on right-click stab)
    air_mass = filt_noise(rng, n, 110.0, 340.0) * vel_env * (0.58 if heavy else 0.18)

    # 5. Razor forged-steel edge air-cut (high-velocity slice shimmer)
    blade_air = filt_noise(rng, n, 5400.0, 11500.0) * edge_env * (0.36 if heavy else 0.32)

    dry = 0.84 * vortex_main + 0.68 * blade_shear + 0.30 * wrist + air_mass + blade_air
    dry = np.tanh(dry * (1.22 if heavy else 1.12)) / np.tanh(1.22 if heavy else 1.12)

    # Subtle 1st-person directional arc across the screen (L->R or R->L) while keeping core centered for 3D reuse.
    arc = pan_dir * 0.16 * (2.0 * u - 1.0)
    left = dry * (1.0 - arc)
    right = dry * (1.0 + arc)
    write_wav(name, np.column_stack([left, right]), 0.54 if heavy else 0.45, rng)


def synth_deploy() -> None:
    # Iconic CS2 Karambit unsheath: Kydex/steel draw scrape + crisp ring-spin whip + handle catch snap.
    rng = np.random.default_rng(93_301)
    n = round(0.42 * RATE)
    t = np.arange(n, dtype=np.float64) / RATE

    # 1. Metallic sheath draw friction (0.005..0.18 s) with real forged-steel modes
    draw_env = env_ad(t, 0.004, 0.012, 0.085)
    sheath_scrape = filt_noise(rng, n, 2400.0, 9600.0) * draw_env * 0.52
    blade_ring = forged_blade_ring(
        t, rng, 0.006,
        [(1840.0, 0.34, 0.048), (3290.0, 0.36, 0.042), (5180.0, 0.26, 0.032), (7420.0, 0.16, 0.022)],
    )
    # 2. Curved blade finger-ring whip whoosh (0.09..0.24 s)
    whip_u = np.clip((t - 0.08) / 0.16, 0.0, 1.0)
    whip_env = np.exp(-((t - 0.155) / 0.045) ** 2)
    whip = swept_svf_bandpass(rng.standard_normal(n), 2100.0 - 1250.0 * whip_u, q=2.1) * whip_env * 0.42
    # 3. Sharp Karambit handle palm/finger-ring catch snap (0.285 s)
    catch_n = filt_noise(rng, n, 1400.0, 7800.0) * env_ad(t, 0.285, 0.0004, 0.009)
    catch_metal = forged_blade_ring(t, rng, 0.285, [(2420.0, 0.42, 0.016), (4190.0, 0.24, 0.011)])
    catch_palm = filt_noise(rng, n, 140.0, 480.0) * env_ad(t, 0.285, 0.001, 0.016)

    dry = sheath_scrape + 0.62 * blade_ring + whip + 0.48 * catch_n + 0.44 * catch_metal + 0.28 * catch_palm
    dry = np.tanh(dry * 1.22) / np.tanh(1.22)
    write_wav("knife_deploy", np.column_stack([dry, dry]), 0.46, rng)


def synth_spin() -> None:
    # Crisp finger-ring bearing flick + rhythmic curved-blade air flutter (F-R inspect spam).
    rng = np.random.default_rng(94_409)
    n = round(0.18 * RATE)
    t = np.arange(n, dtype=np.float64) / RATE
    u = t / 0.18

    flick = forged_blade_ring(t, rng, 0.002, [(2950.0, 0.36, 0.012), (5120.0, 0.22, 0.009)])
    flick_n = filt_noise(rng, n, 2400.0, 8800.0) * env_ad(t, 0.001, 0.0003, 0.0065) * 0.36
    flutter_env = np.exp(-((t - 0.075) / 0.040) ** 2)
    flutter = swept_svf_bandpass(rng.standard_normal(n), 2400.0 - 1100.0 * u, q=2.5) * flutter_env * 0.48
    dry = np.tanh((flick + flick_n + flutter) * 1.15) / np.tanh(1.15)
    write_wav("knife_spin", np.column_stack([dry, dry]), 0.34, rng)


def synth_hit_wall() -> None:
    # Forged steel blade striking concrete/sandstone: spark crack + tightly damped blade ring + stone scrape.
    rng = np.random.default_rng(95_511)
    n = round(0.21 * RATE)
    t = np.arange(n, dtype=np.float64) / RATE

    spark = filt_noise(rng, n, 3200.0, 13500.0) * env_ad(t, 0.0, 0.00018, 0.0055)
    scrape = filt_noise(rng, n, 1100.0, 5600.0) * env_ad(t, 0.001, 0.0006, 0.022)
    ring = forged_blade_ring(
        t, rng, 0.0,
        [(2180.0, 0.46, 0.036), (3740.0, 0.38, 0.028), (5920.0, 0.24, 0.020), (8350.0, 0.12, 0.014)],
    )
    stone_thud = filt_noise(rng, n, 140.0, 520.0) * env_ad(t, 0.0, 0.0005, 0.015)
    dry = 0.72 * spark + 0.56 * scrape + 0.74 * ring + 0.34 * stone_thud
    dry = np.tanh(dry * 1.32) / np.tanh(1.32)
    write_wav("knife_hit_wall", np.column_stack([dry, dry]), 0.54, rng)


def synth_hit_flesh(backstab: bool) -> None:
    rng = np.random.default_rng(96_623 if backstab else 96_613)
    dur = 0.30 if backstab else 0.22
    n = round(dur * RATE)
    t = np.arange(n, dtype=np.float64) / RATE

    # 1. Tactical kevlar/cloth slice rip (sharp mid-high tear)
    rip = filt_noise(rng, n, 1650.0, 7800.0) * env_ad(t, 0.0, 0.00035, 0.032 if backstab else 0.020)
    # 2. Body impact punch (deeper & heavier on lethal backstab)
    f0 = 104.0 if backstab else 142.0
    f1 = 36.0 if backstab else 56.0
    f_now = f1 + (f0 - f1) * np.exp(-t / (0.028 if backstab else 0.018))
    thud = np.sin(2.0 * np.pi * np.cumsum(f_now) / RATE) * env_ad(t, 0.0, 0.0007, 0.052 if backstab else 0.028)
    chest_noise = filt_noise(rng, n, 85.0, 380.0) * env_ad(t, 0.0, 0.001, 0.044 if backstab else 0.024)
    # 3. Visceral layered armor-plate crunch on backstab
    armor = filt_noise(rng, n, 520.0, 2400.0) * env_ad(t, 0.006, 0.0012, 0.042 if backstab else 0.018)
    blade_cut = forged_blade_ring(t, rng, 0.002, [(2650.0, 0.24, 0.018), (4480.0, 0.16, 0.012)])

    dry = (
        (0.76 if backstab else 0.62) * rip
        + (0.94 if backstab else 0.56) * thud
        + (0.52 if backstab else 0.32) * chest_noise
        + (0.58 if backstab else 0.30) * armor
        + 0.26 * blade_cut
    )
    dry = np.tanh(dry * (1.45 if backstab else 1.25)) / np.tanh(1.45 if backstab else 1.25)
    write_wav("knife_hit_backstab" if backstab else "knife_hit_flesh", np.column_stack([dry, dry]), 0.66 if backstab else 0.52, rng)


def main() -> None:
    synth_deploy()
    synth_slash("knife_slash_1", 91_101, 0.22, f_hi=2050.0, f_lo=470.0, edge_hi=7200.0, pan_dir=+1.0, heavy=False)
    synth_slash("knife_slash_2", 91_107, 0.22, f_hi=2450.0, f_lo=580.0, edge_hi=8200.0, pan_dir=-1.0, heavy=False)
    synth_slash("knife_stab", 92_203, 0.30, f_hi=1220.0, f_lo=235.0, edge_hi=6200.0, pan_dir=+0.5, heavy=True)
    synth_spin()
    synth_hit_wall()
    synth_hit_flesh(backstab=False)
    synth_hit_flesh(backstab=True)


if __name__ == "__main__":
    main()
