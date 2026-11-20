"""Generate Angleline's original AK-style and suppressed-pistol gunshots.

No recordings or third-party samples are used. The only inputs are deterministic
noise, oscillators, filters and synthetic early reflections. Requires NumPy and
SciPy; the generated WAV files are the resources shipped by the Godot project.
"""

from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

SAMPLE_RATE = 48_000
OUTPUT = Path(__file__).resolve().parent


def filtered_noise(rng: np.random.Generator, count: int, low: float, high: float) -> np.ndarray:
    noise = rng.standard_normal(count)
    if low <= 0:
        sos = signal.butter(4, high, btype="lowpass", fs=SAMPLE_RATE, output="sos")
    else:
        sos = signal.butter(3, [low, high], btype="bandpass", fs=SAMPLE_RATE, output="sos")
    result = signal.sosfilt(sos, noise)
    return result / max(float(np.std(result)), 1e-9)


def envelope(t: np.ndarray, start: float, decay: float, attack: float) -> np.ndarray:
    local = t - start
    active = local >= 0
    positive = np.maximum(local, 0.0)
    return active * (1.0 - np.exp(-positive / attack)) * np.exp(-positive / decay)


def sweep(t: np.ndarray, start_hz: float, end_hz: float, glide: float) -> np.ndarray:
    phase = end_hz * t + (start_hz - end_hz) * glide * (1.0 - np.exp(-t / glide))
    return np.sin(2.0 * np.pi * phase)


def mechanical(
    t: np.ndarray,
    rng: np.random.Generator,
    start: float,
    brightness: float,
    level: float,
) -> np.ndarray:
    local = np.maximum(t - start, 0.0)
    active = t >= start
    noise = filtered_noise(rng, t.size, 900.0, 7_800.0 * brightness)
    impact = noise * envelope(t, start, 0.0065, 0.00012)
    ring = np.zeros_like(t)
    for frequency, weight, decay in [
        (1_430.0 * brightness, 0.42, 0.020),
        (2_570.0 * brightness, 0.28, 0.014),
        (4_130.0 * brightness, 0.17, 0.009),
    ]:
        ring += weight * np.sin(2.0 * np.pi * frequency * local) * active * np.exp(-local / decay)
    ring *= (1.0 - np.exp(-local / 0.00018)) * active
    return level * (0.52 * impact + ring)


def dry_shot(kind: str, rng: np.random.Generator, variant: int) -> np.ndarray:
    duration = 0.84 if kind == "ak47" else 0.58
    t = np.arange(round(duration * SAMPLE_RATE), dtype=np.float64) / SAMPLE_RATE
    tuning = 1.0 + (variant - 1) * 0.018

    if kind == "ak47":
        crack = filtered_noise(rng, t.size, 2_200.0, 11_500.0)
        crack *= envelope(t, 0.0, 0.0135, 0.00009) * 0.90
        body_noise = filtered_noise(rng, t.size, 480.0, 6_800.0)
        body_texture = 0.88 + 0.12 * np.sin(2.0 * np.pi * 730.0 * t)
        body = body_noise * body_texture * envelope(t, 0.0, 0.041, 0.00016) * 0.76
        low_noise = filtered_noise(rng, t.size, 0.0, 260.0)
        low = (0.78 * sweep(t, 158.0 * tuning, 57.0, 0.025) + 0.22 * low_noise)
        low *= envelope(t, 0.0, 0.066, 0.0007) * 0.67
        mechanism = mechanical(t, rng, 0.033 + variant * 0.0011, 1.0, 0.14)
        mechanism += mechanical(t, rng, 0.066 + variant * 0.0008, 0.82, 0.075)
        return crack + body + low + mechanism

    crack = filtered_noise(rng, t.size, 1_100.0, 7_200.0)
    crack *= envelope(t, 0.0, 0.021, 0.00013) * 0.52
    body_noise = filtered_noise(rng, t.size, 170.0, 3_100.0)
    body = body_noise * envelope(t, 0.0, 0.057, 0.00025) * 0.68
    low_noise = filtered_noise(rng, t.size, 0.0, 210.0)
    low = (0.66 * sweep(t, 112.0 * tuning, 49.0, 0.030) + 0.34 * low_noise)
    low *= envelope(t, 0.0, 0.074, 0.0008) * 0.52
    mechanism = mechanical(t, rng, 0.025 + variant * 0.0009, 1.16, 0.23)
    mechanism += mechanical(t, rng, 0.071 + variant * 0.0012, 0.96, 0.16)
    return crack + body + low + mechanism


def add_space(kind: str, dry: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    count = dry.size
    t = np.arange(count, dtype=np.float64) / SAMPLE_RATE
    impulse = np.zeros((count, 2), dtype=np.float64)
    impulse[0, :] = 1.0
    if kind == "ak47":
        delays = [0.027, 0.043, 0.079, 0.121, 0.183]
        levels = [0.12, -0.075, 0.056, -0.039, 0.025]
        tail_decay = 0.19
        tail_level = 0.0055
        tail_high = 4_600.0
    else:
        delays = [0.023, 0.051, 0.089, 0.137]
        levels = [0.058, -0.039, 0.026, -0.018]
        tail_decay = 0.13
        tail_level = 0.0035
        tail_high = 3_000.0

    for channel in range(2):
        for index, (delay, level) in enumerate(zip(delays, levels)):
            offset = round((delay + channel * (0.0017 if index % 2 == 0 else -0.0011)) * SAMPLE_RATE)
            pan = 0.82 if (index + channel) % 2 else 1.0
            impulse[offset, channel] += level * pan
        start = 0.034 if kind == "ak47" else 0.029
        local = np.maximum(t - start, 0.0)
        diffuse = filtered_noise(rng, count, 110.0, tail_high)
        diffuse *= (t >= start) * (1.0 - np.exp(-local / 0.012)) * np.exp(-local / tail_decay)
        impulse[:, channel] += tail_level * diffuse

    stereo = np.column_stack([
        signal.fftconvolve(dry, impulse[:, channel], mode="full")[:count]
        for channel in range(2)
    ])
    drive = 1.35 if kind == "ak47" else 1.12
    stereo = np.tanh(stereo * drive) / np.tanh(drive)
    stereo -= np.mean(stereo, axis=0, keepdims=True)

    fade_count = round(0.045 * SAMPLE_RATE)
    fade = np.ones(count)
    fade[-fade_count:] = np.cos(np.linspace(0.0, np.pi / 2.0, fade_count)) ** 2
    stereo *= fade[:, None]
    peak = float(np.max(np.abs(stereo)))
    # Leave headroom for ten-voice round-robin playback. A 30-shot AK burst
    # peaks below -1 dBFS; the suppressed pistol remains several dB quieter.
    target = 0.46 if kind == "ak47" else 0.42
    return stereo * (target / max(peak, 1e-9))


def render(kind: str, variant: int) -> Path:
    rng = np.random.default_rng((11_003 if kind == "ak47" else 22_003) + variant)
    dry = dry_shot(kind, rng, variant)
    stereo = add_space(kind, dry, rng)
    dither = rng.uniform(-0.5, 0.5, stereo.shape) / 32_768.0
    pcm = np.rint(np.clip(stereo + dither, -1.0, 1.0) * 32_767.0).astype("<i2")
    path = OUTPUT / f"{kind}_fire_{variant + 1:02d}.wav"
    wavfile.write(path, SAMPLE_RATE, pcm)
    active = np.abs(stereo[: round((0.12 if kind == "ak47" else 0.10) * SAMPLE_RATE)])
    rms = float(np.sqrt(np.mean(active ** 2)))
    print(
        f"{path.name}: {stereo.shape[0] / SAMPLE_RATE:.2f}s, "
        f"peak={20 * np.log10(np.max(np.abs(stereo))):.2f} dBFS, "
        f"active_rms={20 * np.log10(max(rms, 1e-9)):.2f} dBFS"
    )
    return path


def main() -> None:
    for weapon in ("ak47", "usp_s"):
        for variant in range(3):
            render(weapon, variant)


if __name__ == "__main__":
    main()
