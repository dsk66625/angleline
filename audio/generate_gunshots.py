"""Synthesize Angleline's studio-grade 48 kHz firearm & mechanical SFX bank.

Covers AK-47 (7.62mm), USP-S (.45 suppressed), M4A1-S (5.56mm silenced &
unsilenced + threaded silencer attach/detach), and AWP (.338 Lapua Magnum +
heavy 4-stage bolt cycle + optical scope detent).

Zero third-party recordings: 100% deterministic ballistics/foley DSP using
asymmetric N-wave shock transients, multi-band saturation, damped steel action
modes, and early-reflection slapback tails with mono-centered direct attacks
for crisp 3D spatial localization.
"""

from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io import wavfile

SAMPLE_RATE = 48_000
OUTPUT = Path(__file__).resolve().parent


def filt_noise(rng: np.random.Generator, n: int, lo: float, hi: float, order: int = 3) -> np.ndarray:
    x = rng.standard_normal(n)
    hi = min(hi, SAMPLE_RATE * 0.47)
    if lo <= 1.0:
        sos = signal.butter(order, hi, btype="lowpass", fs=SAMPLE_RATE, output="sos")
    else:
        sos = signal.butter(order, [lo, hi], btype="bandpass", fs=SAMPLE_RATE, output="sos")
    y = signal.sosfilt(sos, x)
    return y / max(float(np.std(y)), 1e-9)


def env_ad(t: np.ndarray, start: float, attack: float, decay: float) -> np.ndarray:
    u = np.maximum(t - start, 0.0)
    active = (t >= start).astype(np.float64)
    return active * (1.0 - np.exp(-u / max(attack, 1e-5))) * np.exp(-u / max(decay, 1e-5))


def blast_n_wave(t: np.ndarray, f_start: float, f_end: float, glide: float, decay: float) -> np.ndarray:
    """Asymmetric muzzle-pressure shockwave (fast compression + negative rarefaction)."""
    f_now = f_end + (f_start - f_end) * np.exp(-t / glide)
    phase = 2.0 * np.pi * np.cumsum(f_now) / SAMPLE_RATE
    # Asymmetric waveform (fundamental + 2nd harmonic) mimics real acoustic shock punch.
    wave = np.sin(phase) + 0.34 * np.sin(2.0 * phase + 0.4) - 0.14 * np.cos(3.0 * phase)
    env = (1.0 - np.exp(-t / 0.00035)) * np.exp(-t / decay)
    return wave * env


def asym_saturate(x: np.ndarray, drive: float, bias: float = 0.12) -> np.ndarray:
    """Warm asymmetric analog/ballistic waveshaper for visceral punch without harsh fizz."""
    y = np.tanh((x + bias * x * np.abs(x)) * drive) / np.tanh(drive)
    return y


def steel_action(
    t: np.ndarray,
    rng: np.random.Generator,
    start: float,
    modes: list[tuple[float, float, float]],
    noise_lo: float,
    noise_hi: float,
    noise_decay: float,
    level: float,
) -> np.ndarray:
    u = np.maximum(t - start, 0.0)
    active = (t >= start).astype(np.float64)
    impact = filt_noise(rng, t.size, noise_lo, noise_hi) * env_ad(t, start, 0.00018, noise_decay)
    ring = np.zeros_like(t)
    excite = rng.standard_normal(t.size)
    for hz, weight, dec in modes:
        env = active * (1.0 - np.exp(-u / 0.00025)) * np.exp(-u / dec)
        q = max(6.0, min(26.0, hz * dec * 0.42))
        b, a = signal.iirpeak(min(hz, SAMPLE_RATE * 0.45), q, fs=SAMPLE_RATE)
        res = signal.lfilter(b, a, excite * env)
        res /= max(float(np.max(np.abs(res))), 1e-9)
        ring += weight * (0.65 * res + 0.35 * np.sin(2.0 * np.pi * hz * u)) * env
    return level * (0.58 * impact + 0.62 * ring)


def add_ballistic_space(
    dry: np.ndarray,
    rng: np.random.Generator,
    taps: list[tuple[float, float]],
    tail_start: float,
    tail_decay: float,
    tail_level: float,
    tail_lo: float,
    tail_hi: float,
    drive: float,
) -> np.ndarray:
    """Keep direct shot centered (L==R) for crisp 3D panning; add natural early slapback & stereo tail."""
    n = dry.size
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    ir = np.zeros((n, 2), dtype=np.float64)
    ir[0, :] = 1.0
    for ch in range(2):
        for idx, (delay_s, gain) in enumerate(taps):
            # Tiny stereo reflection spread (1.2 ms) keeps initial crack mono-locked while adding spaciousness.
            jitter = (0.0012 if idx % 2 == 0 else -0.0009) * (1 if ch == 1 else 0)
            off = round((delay_s + jitter) * SAMPLE_RATE)
            if 1 <= off < n:
                ir[off, ch] += gain * (0.90 if (idx + ch) % 2 else 1.0)
        if tail_level > 0.0:
            local = np.maximum(t - tail_start, 0.0)
            diffuse = filt_noise(rng, n, tail_lo, tail_hi)
            diffuse *= (t >= tail_start) * (1.0 - np.exp(-local / 0.014)) * np.exp(-local / tail_decay)
            ir[:, ch] += tail_level * diffuse
    stereo = np.column_stack([
        signal.fftconvolve(dry, ir[:, ch], mode="full")[:n]
        for ch in range(2)
    ])
    stereo = asym_saturate(stereo, drive, 0.08)
    stereo -= np.mean(stereo, axis=0, keepdims=True)
    return stereo


def write_wav(name: str, stereo: np.ndarray, target_peak: float, rng: np.random.Generator, fade_s: float = 0.042) -> None:
    n = stereo.shape[0]
    fade_n = min(round(fade_s * SAMPLE_RATE), n // 4)
    fade = np.ones(n, dtype=np.float64)
    fade[-fade_n:] = np.cos(np.linspace(0.0, np.pi * 0.5, fade_n)) ** 2
    stereo = stereo * fade[:, None]
    peak = float(np.max(np.abs(stereo)))
    stereo = stereo * (target_peak / max(peak, 1e-9))
    dither = rng.uniform(-0.5, 0.5, stereo.shape) / 32_768.0
    pcm = np.rint(np.clip(stereo + dither, -1.0, 1.0) * 32_767.0).astype("<i2")
    pcm[-2:, :] = 0
    path = OUTPUT / f"{name}.wav"
    wavfile.write(path, SAMPLE_RATE, pcm)
    act_n = min(n, round(0.12 * SAMPLE_RATE))
    rms = float(np.sqrt(np.mean((pcm[:act_n].astype(np.float64) / 32767.0) ** 2)))
    print(
        f"{path.name:<28s} {n / SAMPLE_RATE:.2f}s  "
        f"peak={20 * np.log10(np.max(np.abs(pcm)) / 32767.0):+.1f} dBFS  "
        f"rms120={20 * np.log10(max(rms, 1e-9)):+.1f} dBFS"
    )


def synth_ak47(variant: int) -> None:
    # CS2 / Insurgency 7.62x39mm AK-47: visceral supersonic crack, heavy chest punch,
    # fierce woody/stamped-steel midrange bark, unmistakable AK bolt-carrier rattle.
    rng = np.random.default_rng(11_103 + variant * 73)
    n = round(0.84 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    tune = 1.0 + (variant - 1) * 0.022

    # 1. Sub-millisecond muzzle shock crack
    crack = filt_noise(rng, n, 2300.0, 13500.0) * env_ad(t, 0.0, 0.00008, 0.0115)
    snap = filt_noise(rng, n, 4800.0, 15500.0) * env_ad(t, 0.0, 0.00006, 0.0042)
    # 2. Aggressive 7.62 midrange bark (saturated gritty growl)
    bark_mid = filt_noise(rng, n, 360.0 * tune, 2400.0) * env_ad(t, 0.0, 0.00018, 0.038)
    bark_hi = filt_noise(rng, n, 1200.0, 5600.0) * env_ad(t, 0.0005, 0.00025, 0.025)
    # 3. Heavy chest-thump asymmetric blast wave
    chest = blast_n_wave(t, 168.0 * tune, 54.0, 0.022, 0.068)
    sub_rumble = filt_noise(rng, n, 38.0, 210.0) * env_ad(t, 0.0, 0.0008, 0.072)
    # 4. Stamped-steel AK receiver & gas-piston bolt cycle (29ms recoil back + 62ms slam forward)
    bolt = steel_action(
        t, rng, 0.029 + variant * 0.0012,
        [(1180.0 * tune, 0.45, 0.016), (2390.0 * tune, 0.34, 0.012), (4120.0, 0.22, 0.008)],
        950.0, 7600.0, 0.0055, 0.24,
    )
    bolt += steel_action(
        t, rng, 0.062 + variant * 0.0010,
        [(920.0 * tune, 0.42, 0.014), (1940.0 * tune, 0.30, 0.011), (3450.0, 0.16, 0.007)],
        700.0, 6200.0, 0.0065, 0.15,
    )
    dry = 1.05 * crack + 0.56 * snap + 0.96 * bark_mid + 0.72 * bark_hi + 0.66 * chest + 0.26 * sub_rumble + bolt
    dry = asym_saturate(dry, 1.42, 0.12)
    stereo = add_ballistic_space(
        dry, rng,
        taps=[(0.026, 0.12), (0.052, -0.078), (0.091, 0.050), (0.145, -0.032), (0.215, 0.018)],
        tail_start=0.030, tail_decay=0.148, tail_level=0.0056, tail_lo=130.0, tail_hi=3600.0, drive=1.15,
    )
    write_wav(f"ak47_fire_{variant + 1:02d}", stereo, 0.62, rng)


def synth_usps(variant: int) -> None:
    # Iconic CS2 USP-S "pfft-clack!": ultra-tight suppressed gas vent + crisp bright steel slide blowback.
    rng = np.random.default_rng(22_203 + variant * 67)
    n = round(0.58 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    tune = 1.0 + (variant - 1) * 0.020

    puff = filt_noise(rng, n, 1450.0 * tune, 8200.0) * env_ad(t, 0.0, 0.00012, 0.0135)
    baffle = filt_noise(rng, n, 320.0, 2600.0) * env_ad(t, 0.0, 0.00022, 0.028)
    thump = blast_n_wave(t, 148.0 * tune, 62.0, 0.018, 0.042)
    # Crisp steel pistol slide snap-back (14ms) + return lock (43ms)
    slide = steel_action(
        t, rng, 0.014 + variant * 0.0008,
        [(1890.0 * tune, 0.52, 0.014), (3420.0 * tune, 0.36, 0.010), (5650.0, 0.20, 0.006)],
        1600.0, 9400.0, 0.0042, 0.36,
    )
    slide += steel_action(
        t, rng, 0.043 + variant * 0.0010,
        [(1540.0 * tune, 0.44, 0.012), (2880.0 * tune, 0.28, 0.009)],
        1200.0, 7200.0, 0.0048, 0.22,
    )
    dry = 0.72 * puff + 0.58 * baffle + 0.46 * thump + slide
    dry = asym_saturate(dry, 1.25, 0.08)
    stereo = add_ballistic_space(
        dry, rng,
        taps=[(0.021, 0.065), (0.048, -0.042), (0.086, 0.026)],
        tail_start=0.025, tail_decay=0.115, tail_level=0.0038, tail_lo=160.0, tail_hi=3200.0, drive=1.08,
    )
    write_wav(f"usp_s_fire_{variant + 1:02d}", stereo, 0.46, rng)


def synth_m4_silenced(variant: int) -> None:
    # Iconic CS2 M4A1-S Silenced "thwip-tck!": tight pneumatic baffle burst, warm muted punch,
    # surgical AR-15 bolt-carrier & buffer-spring snap, super clean non-fatiguing tail.
    rng = np.random.default_rng(33_101 + variant * 83)
    n = round(0.46 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    tune = 1.0 + (variant - 1) * 0.020

    thwip = filt_noise(rng, n, 1150.0 * tune, 5800.0) * env_ad(t, 0.0, 0.00018, 0.0155)
    vent = filt_noise(rng, n, 260.0, 1750.0) * env_ad(t, 0.0, 0.00035, 0.032)
    thump = blast_n_wave(t, 178.0 * tune, 76.0, 0.015, 0.036)
    bolt = steel_action(
        t, rng, 0.019 + variant * 0.0009,
        [(2320.0 * tune, 0.46, 0.012), (3980.0 * tune, 0.30, 0.009), (6200.0, 0.16, 0.005)],
        1800.0, 8800.0, 0.0038, 0.28,
    )
    buffer_lock = steel_action(
        t, rng, 0.046 + variant * 0.0008,
        [(1340.0 * tune, 0.34, 0.014), (2750.0, 0.22, 0.009)],
        900.0, 5600.0, 0.0050, 0.14,
    )
    dry = 0.78 * thwip + 0.56 * vent + 0.48 * thump + bolt + buffer_lock
    dry = asym_saturate(dry, 1.18, 0.06)
    stereo = add_ballistic_space(
        dry, rng,
        taps=[(0.019, 0.052), (0.043, -0.034), (0.078, 0.020)],
        tail_start=0.022, tail_decay=0.095, tail_level=0.0030, tail_lo=150.0, tail_hi=2800.0, drive=1.06,
    )
    write_wav(f"m4a1s_sil_{variant + 1:02d}", stereo, 0.43, rng, fade_s=0.035)


def synth_m4_unsilenced(variant: int) -> None:
    # 5.56x45mm NATO unsilenced carbine crack: distinctly sharper, brighter, snappier
    # than 7.62mm AK-47 with tighter high-velocity whip and crisp AR buffer cycle.
    rng = np.random.default_rng(34_403 + variant * 89)
    n = round(0.78 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    tune = 1.0 + (variant - 1) * 0.020

    whip = filt_noise(rng, n, 2900.0, 14800.0) * env_ad(t, 0.0, 0.00007, 0.0105)
    crack = filt_noise(rng, n, 950.0 * tune, 5800.0) * env_ad(t, 0.0, 0.00014, 0.028)
    bark = filt_noise(rng, n, 260.0, 1450.0) * env_ad(t, 0.0, 0.00025, 0.044)
    punch = blast_n_wave(t, 205.0 * tune, 68.0, 0.016, 0.050)
    bolt = steel_action(
        t, rng, 0.022 + variant * 0.0008,
        [(2180.0 * tune, 0.42, 0.013), (3860.0 * tune, 0.28, 0.009)],
        1500.0, 8600.0, 0.0042, 0.22,
    )
    dry = 0.96 * whip + 0.84 * crack + 0.64 * bark + 0.62 * punch + bolt
    dry = asym_saturate(dry, 1.48, 0.12)
    stereo = add_ballistic_space(
        dry, rng,
        taps=[(0.024, 0.13), (0.049, -0.088), (0.088, 0.058), (0.140, -0.038)],
        tail_start=0.028, tail_decay=0.175, tail_level=0.0068, tail_lo=150.0, tail_hi=4800.0, drive=1.18,
    )
    write_wav(f"m4a1s_raw_{variant + 1:02d}", stereo, 0.60, rng)


def synth_m4_silencer(attaching: bool) -> None:
    rng = np.random.default_rng(39_733 if attaching else 39_719)
    n = round(2.70 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    dry = np.zeros(n, dtype=np.float64)
    # 3 distinct knurled-steel helical thread turns
    for k in range(3):
        # VmRig._silencer_hands: the three 0.45 s rotations start later on attachment.
        center = (1.089 if attaching else 0.711) + k * 0.45
        g_env = np.exp(-((t - center) / 0.115) ** 2)
        base_f = (1620.0 + k * 240.0) if attaching else (2180.0 - k * 220.0)
        scrape_n = filt_noise(rng, n, base_f * 0.72, base_f * 2.8)
        thread_chatter = 0.70 + 0.30 * np.sin(2.0 * np.pi * (42.0 + k * 7.0) * t)
        modal = (
            filt_noise(rng, n, base_f * 0.94, base_f * 1.06) * 0.55
            + filt_noise(rng, n, base_f * 1.66, base_f * 1.82) * 0.35
        )
        dry += (0.55 * scrape_n + 0.55 * modal) * thread_chatter * g_env
        # Subtle wrist grip readjustment rustle between turns
        dry += filt_noise(rng, n, 450.0, 1900.0) * np.exp(-((t - (center + 0.19)) / 0.045) ** 2) * 0.08
    # Crisp spring-loaded detent lock/unlock click
    click_t = 2.26 if attaching else 0.42
    dry += steel_action(
        t, rng, click_t,
        [(1480.0, 0.48, 0.016), (2940.0, 0.42, 0.011), (4820.0, 0.24, 0.007)],
        1400.0, 8500.0, 0.0045, 0.85,
    )
    dry = asym_saturate(dry, 1.15, 0.04)
    stereo = np.column_stack([dry, dry])
    write_wav("m4a1s_silencer_attach" if attaching else "m4a1s_silencer_detach", stereo, 0.36, rng, fade_s=0.03)


def synth_awp_fire(variant: int) -> None:
    # Jaw-dropping CS2 / Valorant Operator .338 Lapua Magnum cannon BOOM:
    # violent supersonic whip-crack, seismic sub-chest shockwave, wide roaring barrel blast,
    # precision steel receiver ring, and sweeping multi-tap canyon/courtyard thunder tail.
    rng = np.random.default_rng(71_101 + variant * 107)
    n = round(1.22 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    tune = 1.0 + (variant - 1) * 0.018

    # 1. Violent supersonic crack (first 8 ms)
    crack = filt_noise(rng, n, 2200.0, 15200.0) * env_ad(t, 0.0, 0.00006, 0.013)
    # 2. Massive .338 Magnum sub-chest shockwave (136 -> 38 Hz explosive punch, clean decay)
    cannon = blast_n_wave(t, 136.0 * tune, 38.0, 0.026, 0.076)
    sub_boom = filt_noise(rng, n, 34.0, 165.0) * env_ad(t, 0.0, 0.0008, 0.092)
    # 3. Thunderous mid-bass muzzle roar
    roar = filt_noise(rng, n, 185.0, 1850.0 * tune) * env_ad(t, 0.0, 0.00020, 0.056)
    bite = filt_noise(rng, n, 1050.0, 4800.0) * env_ad(t, 0.0003, 0.00025, 0.032)
    # 4. Precision steel chassis/muzzle-brake ring
    chassis = steel_action(
        t, rng, 0.003,
        [(740.0 * tune, 0.30, 0.026), (1680.0 * tune, 0.26, 0.020), (3120.0, 0.16, 0.012)],
        1200.0, 6800.0, 0.007, 0.20,
    )
    dry = 1.24 * crack + 1.05 * cannon + 0.44 * sub_boom + 0.96 * roar + 0.68 * bite + chassis
    dry = asym_saturate(dry, 1.48, 0.13)
    stereo = add_ballistic_space(
        dry, rng,
        taps=[(0.035, 0.16), (0.078, -0.105), (0.142, 0.068), (0.228, -0.042), (0.340, 0.022)],
        tail_start=0.038, tail_decay=0.22, tail_level=0.0075, tail_lo=75.0, tail_hi=3000.0, drive=1.18,
    )
    write_wav(f"awp_fire_{variant + 1:02d}", stereo, 0.78, rng, fade_s=0.09)


def synth_awp_bolt() -> None:
    # 4-stage crisp heavy precision rifle bolt cycle:
    # (1) bolt handle unlock click, (2) oiled-steel pull back + brass ping, (3) forward feed, (4) heavy lock clunk.
    rng = np.random.default_rng(78_521)
    n = round(0.62 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    # 1. Handle lift unlock (0.025 s)
    p1 = steel_action(t, rng, 0.025, [(1860.0, 0.45, 0.014), (3450.0, 0.32, 0.010)], 1500.0, 8800.0, 0.005, 0.62)
    # 2. Rear bolt slide scrape (0.12..0.20 s) + ejected brass shell tick (0.19 s)
    slide_back = filt_noise(rng, n, 1400.0, 6800.0) * np.exp(-((t - 0.155) / 0.024) ** 2) * 0.36
    slide_back += filt_noise(rng, n, 520.0, 1400.0) * np.exp(-((t - 0.155) / 0.020) ** 2) * 0.20
    brass = steel_action(t, rng, 0.195, [(4620.0, 0.32, 0.022), (7350.0, 0.20, 0.016)], 3000.0, 9500.0, 0.003, 0.24)
    # 3. Forward bolt slide (0.32..0.39 s)
    slide_fwd = filt_noise(rng, n, 1200.0, 6000.0) * np.exp(-((t - 0.345) / 0.020) ** 2) * 0.32
    # 4. Solid heavy bolt lock-down clunk (0.415 s)
    p4 = steel_action(t, rng, 0.415, [(840.0, 0.56, 0.020), (1790.0, 0.44, 0.014), (3280.0, 0.26, 0.009)], 900.0, 7400.0, 0.006, 0.78)
    dry = asym_saturate(p1 + slide_back + brass + slide_fwd + p4, 1.15, 0.05)
    write_wav("awp_bolt", np.column_stack([dry, dry]), 0.42, rng, fade_s=0.028)


def synth_awp_zoom() -> None:
    # Iconic CS2 precision optical magnification detent click (tight dual-transient, zero synthetic beep).
    rng = np.random.default_rng(78_401)
    n = round(0.11 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    c1 = steel_action(t, rng, 0.001, [(2450.0, 0.40, 0.0075), (4680.0, 0.28, 0.005)], 2200.0, 10500.0, 0.0028, 0.72)
    c2 = steel_action(t, rng, 0.022, [(1780.0, 0.38, 0.0085), (3420.0, 0.24, 0.0055)], 1400.0, 7800.0, 0.0032, 0.54)
    lens_thud = filt_noise(rng, n, 180.0, 620.0) * env_ad(t, 0.001, 0.0005, 0.009) * 0.24
    dry = asym_saturate(c1 + c2 + lens_thud, 1.12, 0.03)
    write_wav("awp_zoom", np.column_stack([dry, dry]), 0.36, rng, fade_s=0.012)


def main() -> None:
    for v in range(3):
        synth_ak47(v)
    for v in range(3):
        synth_usps(v)
    for v in range(3):
        synth_m4_silenced(v)
    for v in range(3):
        synth_m4_unsilenced(v)
    synth_m4_silencer(False)
    synth_m4_silencer(True)
    for v in range(3):
        synth_awp_fire(v)
    synth_awp_bolt()
    synth_awp_zoom()


if __name__ == "__main__":
    main()
