"""Bake a seamless four-channel data texture for the first-person materials."""
from pathlib import Path

import numpy as np
from PIL import Image


def bake():
    size = 512
    rng = np.random.default_rng(2301)
    y, x = np.mgrid[:size, :size] / size

    def cloud(width, height):
        # Periodic, interpolated value noise. All dimensions wrap at a tile.
        field = rng.standard_normal((height, width))
        u, v = x * width, y * height
        i, j = u.astype(int), v.astype(int)
        a, b = u - i, v - j
        a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
        east, south = (i + 1) % width, (j + 1) % height
        return ((1 - a) * field[j, i] + a * field[j, east]) * (1 - b) + (
            (1 - a) * field[south, i] + a * field[south, east]
        ) * b

    def wave(phase):
        return np.sin(2 * np.pi * phase)

    grain = rng.standard_normal((size, size))
    mottling = cloud(8, 8) + 0.7 * cloud(21, 21) + 0.4 * cloud(67, 67)
    # R: short machining streaks, fine scuffs, irregular flecks.
    tooling = cloud(9, 420)
    marks = np.maximum(0, cloud(4, 360) - 1.55) * np.maximum(0, cloud(13, 21) + 0.5)
    steel = 0.5 + 0.10 * tooling + 0.055 * grain + 0.06 * mottling + 0.5 * marks
    # G: longitudinal hardwood fibres around knots, with dark earlywood pores.
    fibres = y + 0.032 * cloud(3, 6) + 0.002 * cloud(9, 17) + 0.0006 * grain
    rings = wave(16 * fibres + 0.25 * wave(7 * fibres + x))
    wood = 0.55 + 0.085 * rings - 0.23 * np.maximum(0, -rings) ** 7
    wood += 0.055 * wave(78 * fibres) + 0.08 * cloud(6, 293) + 0.038 * mottling
    # B: offset twill yarns and the wider reinforcement grid of ripstop cloth.
    warp = wave(84 * (x + y))
    weft = wave(84 * (x - y))
    braid = 0.5 + 0.5 * wave(42 * (x + y)) * wave(42 * (x - y))
    grid = np.maximum(wave(12 * x), wave(12 * y))
    cloth = 0.45 + 0.29 * (warp * braid + weft * (1 - braid)) + 0.18 * grid**18
    cloth += 0.04 * grain + 0.04 * mottling
    # A: fine, isotropic leather/polymer stipple.
    pebbles = cloud(122, 122) + 0.35 * cloud(245, 245)
    pebbles = 0.48 + 0.19 * np.tanh(pebbles) + 0.08 * grain + 0.075 * mottling
    data = np.stack([steel, wood, cloth, pebbles], axis=2)
    pixels = np.uint8(np.clip(data * 255 + 0.5, 1, 255))
    Image.fromarray(pixels).save(Path(__file__).with_name("surface_detail.png"))


if __name__ == "__main__":
    bake()
