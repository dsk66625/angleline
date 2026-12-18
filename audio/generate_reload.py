"""Original, centered 48 kHz reload foley. Run python audio/generate_reload.py."""
import numpy as np
from scipy.io import wavfile
from generate_gunshots import OUTPUT, SAMPLE_RATE as FS, steel_action, filt_noise

# Duration, receiver modes, friction cutoff and latch bounce interval.
GUNS = {
    "usp": (2.20, (460, 1560, 3380, 5380), 9100, .013),
    "ak": (2.43, (325, 920, 2120, 3760), 7600, .032),
    "m4": (3.07, (409, 1340, 2690, 4820), 8300, .018),
    "awp": (3.67, (238, 745, 1670, 3140), 6200, .041),
}


def synth(gun, phase, seed):
    duration, modes, high, bounce = GUNS[gun]
    half = .04 * duration  # Hand reaches its keyframe after half the stroke.
    rng = np.random.default_rng(seed)
    t = np.arange(round(FS * (2 * half + .107))) / FS
    dry = np.zeros_like(t)

    def click(at, level, pitch=1.0):
        partials = [(f*pitch, a, d) for f, a, d in zip(
            modes, (.71, .63, .46, .28), (.021, .017, .012, .009))]
        dry[:] += steel_action(t, rng, at, partials, 510, high, .0045, level)
        dry[:] += level * .33 * filt_noise(rng, t.size, 160, modes[1]) * np.exp(-((t-at-.005)/.006)**2)

    def slide(at, end, level):
        u = np.clip((t-at)/(end-at), 0, 1)
        roughness = 1 + .25 * filt_noise(rng, t.size, 30, 140)
        bed = filt_noise(rng, t.size, 580, high*.64)
        dry[:] += level * bed * roughness * np.sin(np.pi*u)**1.7

    if phase == "out":
        click(.002, .82, 1.26)
        click(bounce, .46)
        slide(.009, half*1.8, .15)
        click(half*1.35, .38, .88)
    elif phase == "in":
        click(.001, .3, 1.18)
        slide(.002, half, .18)
        click(half, 1.1, .86)
        click(half+bounce*.54, .6, 1.3)
    else:
        click(.002, .4, 1.26)
        slide(.004, half, .19)
        click(half, .64)
        slide(half, 2*half, .145)
        click(2*half, 1.0, .91)
        click(2*half+bounce*.48, .46, 1.24)

    dry = np.tanh(dry * 1.36)
    dry[-1440:] *= np.linspace(1, 0, 1440)**2
    peak = {"out": .29, "in": .34, "rack": .36}[phase]
    pcm = np.rint(dry * (32767 * peak / np.max(abs(dry)))).astype("<i2")
    pcm[:2] = pcm[-2:] = 0
    name = f"reload_{gun}_{phase}.wav"
    wavfile.write(OUTPUT / name, FS, np.column_stack((pcm, pcm)))
    print(name, len(t)/FS, int(np.max(abs(pcm))))


if __name__ == "__main__":
    for i, gun in enumerate(GUNS):
        for j, phase in enumerate(("out", "in", "rack")):
            synth(gun, phase, 91729 + i*3 + j)
