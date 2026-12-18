"""Procedural 100% original PBR texture & stencil generator for Angleline Dust2.

Synthesizes seamless 512x512 Moroccan desert architectural albedo maps + packed
NRA maps (R=Normal.x, G=Normal.y, B=Roughness, A=Micro-AO) plus weathered
spray-paint site stencils. Zero external or Valve assets.
"""

from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT_DIR = Path(__file__).resolve().parent / "textures"
SIZE = 512


# ---------------------------------------------------------------------------
# Periodic (100% seamlessly tileable) procedural noise utilities
# ---------------------------------------------------------------------------
def _smoothstep(t: np.ndarray) -> np.ndarray:
    return t * t * (3.0 - 2.0 * t)


def tile_noise(size: int, freq: int, seed: int) -> np.ndarray:
    """Seamless periodic 2D value noise in [0, 1] with exact tile period = freq."""
    rng = np.random.default_rng(seed)
    grid = rng.random((freq, freq), dtype=np.float32)
    coords = np.linspace(0.0, float(freq), size, endpoint=False, dtype=np.float32)
    ix = np.floor(coords).astype(np.int32)
    fx = _smoothstep(coords - ix)
    ix0 = ix % freq
    ix1 = (ix + 1) % freq

    v00 = grid[np.ix_(ix0, ix0)]
    v10 = grid[np.ix_(ix0, ix1)]
    v01 = grid[np.ix_(ix1, ix0)]
    v11 = grid[np.ix_(ix1, ix1)]
    vx0 = v00 * (1.0 - fx[None, :]) + v10 * fx[None, :]
    vx1 = v01 * (1.0 - fx[None, :]) + v11 * fx[None, :]
    return vx0 * (1.0 - fx[:, None]) + vx1 * fx[:, None]


def fbm(size: int, base_freq: int, octaves: int, seed: int, persistence: float = 0.5) -> np.ndarray:
    total = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    freq = base_freq
    for o in range(octaves):
        total += amp * tile_noise(size, min(freq, size), seed + o * 131)
        norm += amp
        amp *= persistence
        freq *= 2
    return total / norm


def fbm_aniso(size: int, fx: int, fy: int, octaves: int, seed: int, persistence: float = 0.52) -> np.ndarray:
    """Anisotropic seamless periodic FBM (for wood grain, vertical streaks, wind ripples)."""
    total = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        rng = np.random.default_rng(seed + o * 173)
        gx = min(fx * (1 << o), size)
        gy = min(fy * (1 << o), size)
        grid = rng.random((gy, gx), dtype=np.float32)
        cx = np.linspace(0.0, float(gx), size, endpoint=False, dtype=np.float32)
        cy = np.linspace(0.0, float(gy), size, endpoint=False, dtype=np.float32)
        ix = np.floor(cx).astype(np.int32)
        iy = np.floor(cy).astype(np.int32)
        tx = _smoothstep(cx - ix)
        ty = _smoothstep(cy - iy)
        ix0, ix1 = ix % gx, (ix + 1) % gx
        iy0, iy1 = iy % gy, (iy + 1) % gy
        v00 = grid[np.ix_(iy0, ix0)]
        v10 = grid[np.ix_(iy0, ix1)]
        v01 = grid[np.ix_(iy1, ix0)]
        v11 = grid[np.ix_(iy1, ix1)]
        vx0 = v00 * (1.0 - tx[None, :]) + v10 * tx[None, :]
        vx1 = v01 * (1.0 - tx[None, :]) + v11 * tx[None, :]
        total += amp * (vx0 * (1.0 - ty[:, None]) + vx1 * ty[:, None])
        norm += amp
        amp *= persistence
    return total / norm


def height_to_normal(h: np.ndarray, strength: float = 3.0) -> tuple[np.ndarray, np.ndarray]:
    """Compute tangent-space normal XY in [0, 1] from periodic heightfield h in [0, 1]."""
    # Sobel periodic gradient
    gx = (
        np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)
        + 0.5 * (np.roll(np.roll(h, -1, axis=1), -1, axis=0) - np.roll(np.roll(h, 1, axis=1), -1, axis=0))
        + 0.5 * (np.roll(np.roll(h, -1, axis=1), 1, axis=0) - np.roll(np.roll(h, 1, axis=1), 1, axis=0))
    ) * 0.25 * strength
    gy = (
        np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)
        + 0.5 * (np.roll(np.roll(h, -1, axis=0), -1, axis=1) - np.roll(np.roll(h, 1, axis=0), -1, axis=1))
        + 0.5 * (np.roll(np.roll(h, -1, axis=0), 1, axis=1) - np.roll(np.roll(h, 1, axis=0), 1, axis=1))
    ) * 0.25 * strength
    nx = -gx
    ny = -gy
    nz = np.ones_like(h)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    return np.clip((nx * inv_len) * 0.5 + 0.5, 0.0, 1.0), np.clip((ny * inv_len) * 0.5 + 0.5, 0.0, 1.0)


def save_pbr(name: str, albedo: np.ndarray, height: np.ndarray, roughness: np.ndarray, ao: np.ndarray, normal_strength: float = 3.0) -> None:
    """Save <name>_albedo.png (RGB) and <name>_nra.png (RGBA: Nx, Ny, Rough, AO)."""
    alb_u8 = np.clip(albedo * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(alb_u8, mode="RGB").save(OUT_DIR / f"{name}_albedo.png", optimize=True)

    nx, ny = height_to_normal(height, normal_strength)
    nra = np.stack([nx, ny, np.clip(roughness, 0.04, 1.0), np.clip(ao, 0.0, 1.0)], axis=-1)
    nra_u8 = np.clip(nra * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(nra_u8, mode="RGBA").save(OUT_DIR / f"{name}_nra.png", optimize=True)


def rgb_hex(s: str) -> np.ndarray:
    s = s.lstrip("#")
    return np.array([int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)], dtype=np.float32) / 255.0


def mix(a, b, t):
    return a * (1.0 - t) + b * t


# ---------------------------------------------------------------------------
# 1. Sun-bleached Moroccan desert sand & packed earth (sand_floor)
# ---------------------------------------------------------------------------
def gen_sand_floor() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    macro = fbm(SIZE, 4, 4, 101)
    med = fbm(SIZE, 12, 4, 107)
    fine = fbm(SIZE, 48, 3, 113)
    # Gentle wind-swept sand ripples (subtle organic desert sand, zero zebra stripes!)
    warp = (macro - 0.5) * 0.34 + (med - 0.5) * 0.14
    ripple = 0.5 + 0.5 * np.sin((x * 5.0 + y * 3.0 + warp * 5.5) * math.tau)
    ripple2 = 0.5 + 0.5 * np.sin((x * 10.0 - y * 6.0 - warp * 4.0) * math.tau)
    # Scattered fine organic pebbles & mineral grit (blended multi-scale -> zero square pixels)
    grit_hi = tile_noise(SIZE, 256, 127)
    grit_lo = tile_noise(SIZE, 96, 139)
    pebbles = np.clip((grit_hi * 0.62 + grit_lo * 0.38 - 0.72) / 0.22, 0.0, 1.0) ** 1.4

    height = np.clip(0.48 + 0.027 * ripple + 0.017 * ripple2 + 0.16 * (med - 0.5) + 0.12 * (fine - 0.5) + 0.14 * pebbles, 0.0, 1.0)

    c_light = rgb_hex("#d4c5a8")
    c_mid = rgb_hex("#c6b494")
    c_trough = rgb_hex("#b9a584")
    c_pebble = rgb_hex("#9c8f7b")

    albedo = mix(c_trough[None, None, :], c_mid[None, None, :], np.clip(0.32 + 0.68 * macro, 0, 1)[..., None])
    albedo = mix(albedo, c_light[None, None, :], np.clip(ripple * 0.11 + (med - 0.5) * 0.55 + (fine - 0.5) * 0.20, 0, 1)[..., None])
    albedo = mix(albedo, c_pebble[None, None, :], (pebbles * 0.55)[..., None])

    roughness = np.clip(0.92 - 0.04 * ripple - 0.05 * pebbles + 0.05 * (fine - 0.5), 0.80, 0.98)
    ao = np.clip(0.92 + 0.06 * ripple - 0.06 * (1.0 - macro) + 0.03 * pebbles, 0.78, 1.0)
    save_pbr("sand_floor", albedo, height, roughness, ao, normal_strength=1.5)


# ---------------------------------------------------------------------------
# 2. Sun-baked dusty Moroccan roadway asphalt (asphalt_road)
# ---------------------------------------------------------------------------
def gen_asphalt_road() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    macro = fbm(SIZE, 4, 4, 201)
    dust_drift = fbm(SIZE, 6, 4, 211)
    grain = fbm(SIZE, 48, 3, 223)
    fine_agg = tile_noise(SIZE, 256, 229)
    fine_speck = tile_noise(SIZE, 192, 233)
    # Subtle worn aggregate variation + faint straight expansion seam (authentic road tarmac, no contour loops!)
    wob = (fbm(SIZE, 8, 3, 239) - 0.5) * 0.018
    seam_y = np.minimum(np.abs((y + wob) % 0.5), 0.5 - np.abs((y + wob) % 0.5))
    seam = np.clip(1.0 - seam_y / 0.0055, 0.0, 1.0) * np.clip(macro * 1.4 - 0.3, 0.0, 1.0)

    dust_mask = np.clip((dust_drift - 0.44) * 1.65, 0.0, 0.68)
    agg = (fine_agg * 0.6 + fine_speck * 0.4) - 0.5
    height = np.clip(0.55 + 0.16 * (grain - 0.5) + 0.14 * agg - 0.28 * seam + 0.05 * dust_mask, 0.0, 1.0)

    c_tarmac = rgb_hex("#958e83")
    c_tarmac_dark = rgb_hex("#7e786e")
    c_dust = rgb_hex("#cbb999")
    c_seam = rgb_hex("#5f584d")

    albedo = mix(c_tarmac_dark[None, None, :], c_tarmac[None, None, :], np.clip(0.35 + 0.65 * macro + agg * 0.38, 0, 1)[..., None])
    albedo = mix(albedo, c_dust[None, None, :], (dust_mask * 0.68)[..., None])
    albedo = mix(albedo, c_seam[None, None, :], (seam * 0.62)[..., None])

    roughness = np.clip(0.78 + 0.15 * dust_mask + 0.09 * (grain - 0.5) + 0.10 * seam, 0.64, 0.97)
    ao = np.clip(0.94 - 0.24 * seam - 0.08 * (1.0 - grain), 0.58, 1.0)
    save_pbr("asphalt_road", albedo, height, roughness, ao, normal_strength=2.6)


# ---------------------------------------------------------------------------
# 3. Moroccan limestone cobble / flagstones (cobble)
# ---------------------------------------------------------------------------
def _block_pattern(size: int, row_heights: list[int], cols_per_row: list[int], mortar_px: int, seed: int):
    """Build seamless periodic ashlar/cobble masonry maps: block_id, bevel_h, mortar_mask, rand_tone."""
    rng = np.random.default_rng(seed)
    assert sum(row_heights) == size
    yy, xx = np.mgrid[0:size, 0:size]
    # Subtle mortar wobble using periodic noise
    wobx = (fbm(size, 8, 3, seed + 17) - 0.5) * 3.5
    woby = (fbm(size, 8, 3, seed + 29) - 0.5) * 3.0
    y_w = np.mod(yy + woby, size)
    x_w = np.mod(xx + wobx, size)

    bevel = np.ones((size, size), dtype=np.float32)
    mortar = np.zeros((size, size), dtype=np.float32)
    tone = np.zeros((size, size), dtype=np.float32)
    hue_shift = np.zeros((size, size), dtype=np.float32)

    y0 = 0
    for r_idx, (rh, cols) in enumerate(zip(row_heights, cols_per_row)):
        y1 = y0 + rh
        in_row = (y_w >= y0) & (y_w < y1)
        dy_top = y_w - y0
        dy_bot = y1 - y_w
        dy = np.minimum(dy_top, dy_bot)

        # Irregular column widths summing to size
        raw_w = rng.uniform(0.78, 1.24, size=cols)
        widths = raw_w / raw_w.sum() * size
        edges = np.concatenate([[0.0], np.cumsum(widths)])
        shift = rng.uniform(0.0, size)
        xr = np.mod(x_w + shift, size)

        col_idx = np.clip(np.searchsorted(edges, xr, side="right") - 1, 0, cols - 1)
        dx_left = xr - edges[col_idx]
        dx_right = edges[col_idx + 1] - xr
        dx = np.minimum(dx_left, dx_right)

        dist = np.minimum(dx, dy)
        m_half = mortar_px * 0.5
        m_val = np.clip(1.0 - (dist - m_half) / 2.2, 0.0, 1.0)
        b_val = np.clip((dist - m_half) / 7.5, 0.0, 1.0)
        b_val = np.sqrt(b_val)

        tones_row = rng.uniform(-1.0, 1.0, size=cols).astype(np.float32)
        hues_row = rng.uniform(-1.0, 1.0, size=cols).astype(np.float32)

        mortar = np.where(in_row, m_val, mortar)
        bevel = np.where(in_row, b_val, bevel)
        tone = np.where(in_row, tones_row[col_idx], tone)
        hue_shift = np.where(in_row, hues_row[col_idx], hue_shift)
        y0 = y1

    return bevel, mortar, tone, hue_shift


def gen_cobble() -> None:
    rows = [64, 64, 64, 64, 64, 64, 64, 64]
    cols = [6, 7, 6, 7, 6, 7, 6, 7]
    bevel, mortar, tone, hue = _block_pattern(SIZE, rows, cols, mortar_px=2, seed=307)
    surf = fbm(SIZE, 16, 4, 311)
    micro = fbm(SIZE, 64, 2, 317)
    dust = fbm(SIZE, 6, 3, 331)

    height = np.clip(0.18 + 0.36 * bevel + 0.19 * (surf - 0.5) + 0.06 * (micro - 0.5) - 0.18 * mortar, 0.0, 1.0)

    c_stone = rgb_hex("#c8bba3")
    c_warm = rgb_hex("#cfbb99")
    c_cool = rgb_hex("#bab2a1")
    c_mortar = rgb_hex("#ada088")

    base = mix(c_cool[None, None, :], c_warm[None, None, :], np.clip(0.5 + 0.42 * hue, 0, 1)[..., None])
    base = mix(base, c_stone[None, None, :], 0.38)
    base *= (1.0 + 0.05 * tone + 0.11 * (surf - 0.5))[..., None]
    # Soft sandy mortar fill + subtle surface sand dusting (no harsh cartoon black grid!)
    albedo = mix(base, c_mortar[None, None, :], np.clip(mortar * 0.68, 0, 1)[..., None])
    albedo = mix(albedo, rgb_hex("#d0c1a5")[None, None, :], (np.clip(dust - 0.48, 0, 1) * 0.42)[..., None])

    roughness = np.clip(0.84 + 0.10 * mortar + 0.06 * (micro - 0.5) - 0.05 * tone, 0.72, 0.98)
    ao = np.clip(0.97 - 0.13 * mortar - 0.05 * (1.0 - bevel), 0.68, 1.0)
    save_pbr("cobble", albedo, height, roughness, ao, normal_strength=3.4)


# ---------------------------------------------------------------------------
# 4. Tunnel weathered stone flagging (tunnel_floor)
# ---------------------------------------------------------------------------
def gen_tunnel_floor() -> None:
    rows = [85, 86, 85, 85, 86, 85]
    cols = [5, 4, 5, 4, 5, 4]
    bevel, mortar, tone, hue = _block_pattern(SIZE, rows, cols, mortar_px=5, seed=401)
    surf = fbm(SIZE, 14, 4, 409)
    dust = fbm(SIZE, 6, 3, 419)

    height = np.clip(0.20 + 0.58 * bevel + 0.15 * (surf - 0.5) - 0.22 * mortar, 0.0, 1.0)

    c_cool = rgb_hex("#9a958b")
    c_warm = rgb_hex("#aba08e")
    c_mortar = rgb_hex("#7b7265")

    base = mix(c_cool[None, None, :], c_warm[None, None, :], np.clip(0.45 + 0.38 * hue, 0, 1)[..., None])
    base *= (1.0 + 0.07 * tone + 0.09 * (surf - 0.5))[..., None]
    albedo = mix(base, c_mortar[None, None, :], np.clip(mortar * 0.72, 0, 1)[..., None])
    # Drifted desert sand specks in crevices
    albedo = mix(albedo, rgb_hex("#c2b092")[None, None, :], np.clip((mortar * 0.55 + (dust - 0.52)) * 0.42, 0, 0.45)[..., None])

    roughness = np.clip(0.80 + 0.14 * mortar + 0.08 * (surf - 0.5), 0.66, 0.97)
    ao = np.clip(0.96 - 0.28 * mortar - 0.10 * (1.0 - bevel), 0.62, 1.0)
    save_pbr("tunnel_floor", albedo, height, roughness, ao, normal_strength=3.5)


# ---------------------------------------------------------------------------
# 5. Authentic Moroccan sandstone ashlar wall (sandstone)
# ---------------------------------------------------------------------------
def gen_sandstone() -> None:
    # Multi-height courses (authentic medieval/Moroccan ashlar masonry, NOT uniform bricks!)
    rows = [76, 52, 72, 56, 76, 52, 72, 56]
    cols = [4, 5, 4, 5, 4, 5, 4, 5]
    bevel, mortar, tone, hue = _block_pattern(SIZE, rows, cols, mortar_px=2, seed=503)
    surf = fbm(SIZE, 12, 4, 509)
    pitting = fbm(SIZE, 48, 3, 521)
    weath = fbm(SIZE, 4, 3, 541)

    pits = np.clip((0.34 - pitting) / 0.22, 0.0, 1.0) * (1.0 - mortar)
    height = np.clip(0.22 + 0.38 * bevel + 0.20 * (surf - 0.5) - 0.24 * mortar - 0.16 * pits, 0.0, 1.0)

    c_sand = rgb_hex("#ccb99b")
    c_warm = rgb_hex("#d3b893")
    c_pale = rgb_hex("#d6cab4")
    c_mortar = rgb_hex("#aa9b82")

    base = mix(c_pale[None, None, :], c_warm[None, None, :], np.clip(0.5 + 0.45 * hue, 0, 1)[..., None])
    base = mix(base, c_sand[None, None, :], 0.45)
    base *= (1.0 + 0.046 * tone + 0.115 * (surf - 0.5) + 0.06 * (weath - 0.5))[..., None]
    base *= (1.0 - 0.10 * pits)[..., None]
    albedo = mix(base, c_mortar[None, None, :], np.clip(mortar * 0.70, 0, 1)[..., None])

    roughness = np.clip(0.88 + 0.08 * mortar + 0.05 * pits + 0.05 * (surf - 0.5), 0.76, 0.99)
    ao = np.clip(0.97 - 0.16 * mortar - 0.12 * pits - 0.07 * (1.0 - bevel), 0.64, 1.0)
    save_pbr("sandstone", albedo, height, roughness, ao, normal_strength=3.6)


# ---------------------------------------------------------------------------
# 6. Weathered Moroccan lime stucco plaster with chipped brick peeks (plaster)
# ---------------------------------------------------------------------------
def gen_plaster() -> None:
    macro = fbm(SIZE, 4, 4, 601)
    trowel = fbm(SIZE, 14, 4, 607)
    fine = fbm(SIZE, 64, 3, 613)
    grit = tile_noise(SIZE, 256, 617)
    # Subtle vertical sun/rain stucco patina
    streaks = fbm_aniso(SIZE, 16, 3, 3, 619)
    # Very subtle sparse pitted stucco flaking (clean competitive readability, zero squiggle loops!)
    spall = np.clip((fbm(SIZE, 12, 4, 641) - 0.72) / 0.14, 0.0, 1.0) ** 1.6

    height = np.clip(
        0.64 + 0.15 * (trowel - 0.5) + 0.038 * (fine - 0.5) + 0.012 * (grit - 0.5) - 0.10 * spall,
        0.0, 1.0
    )

    c_stucco = np.array([0.95, 0.93, 0.89], dtype=np.float32)
    c_mottle = np.array([0.85, 0.81, 0.75], dtype=np.float32)
    c_spall = np.array([0.74, 0.67, 0.57], dtype=np.float32)

    albedo = mix(c_mottle[None, None, :], c_stucco[None, None, :], np.clip(0.32 + 0.68 * macro + 0.18 * (trowel - 0.5) + 0.06 * (grit - 0.5), 0, 1)[..., None])
    albedo *= (0.95 + 0.065 * streaks)[..., None]
    albedo = mix(albedo, c_spall[None, None, :], (spall * 0.25)[..., None])

    roughness = np.clip(0.90 + 0.06 * (fine - 0.5) + 0.05 * spall, 0.80, 0.99)
    ao = np.clip(0.97 - 0.16 * spall - 0.05 * (1.0 - trowel), 0.68, 1.0)
    save_pbr("plaster", albedo, height, roughness, ao, normal_strength=2.8)


# ---------------------------------------------------------------------------
# 7. Dressed limestone architectural trim & stairs (stone_trim)
# ---------------------------------------------------------------------------
def gen_stone_trim() -> None:
    rows = [128, 128, 128, 128]
    cols = [3, 3, 3, 3]
    bevel, mortar, tone, hue = _block_pattern(SIZE, rows, cols, mortar_px=3, seed=701)
    chisel = fbm_aniso(SIZE, 36, 8, 3, 709)
    grain = fbm(SIZE, 24, 3, 719)

    height = np.clip(0.28 + 0.52 * bevel + 0.10 * (chisel - 0.5) + 0.08 * (grain - 0.5) - 0.22 * mortar, 0.0, 1.0)

    c_main = rgb_hex("#b5a68d")
    c_alt = rgb_hex("#a5967e")
    c_mortar = rgb_hex("#7f725e")
    base = mix(c_alt[None, None, :], c_main[None, None, :], np.clip(0.5 + 0.45 * hue + 0.18 * (chisel - 0.5), 0, 1)[..., None])
    base *= (1.0 + 0.06 * tone)[..., None]
    albedo = mix(base, c_mortar[None, None, :], np.clip(mortar * 0.85, 0, 1)[..., None])

    roughness = np.clip(0.86 + 0.08 * mortar + 0.06 * (grain - 0.5), 0.74, 0.98)
    ao = np.clip(0.96 - 0.36 * mortar - 0.08 * (1.0 - bevel), 0.52, 1.0)
    save_pbr("stone_trim", albedo, height, roughness, ao, normal_strength=3.6)


# ---------------------------------------------------------------------------
# 8 & 9. UV-mapped CS2 Military & Cargo Crates (crate_wood, crate_olive)
# ---------------------------------------------------------------------------
def _gen_crate(name: str, wood_a: str, wood_b: str, frame_col: str, metal_col: str, stencil_col: str, diagonal: bool, seed: int) -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    grain_v = fbm_aniso(SIZE, 32, 4, 4, seed)
    grain_h = fbm_aniso(SIZE, 4, 32, 4, seed + 19)
    wear = fbm(SIZE, 8, 3, seed + 37)

    # Outer timber frame border (thickness = 0.115 UV)
    bw = 0.115
    in_left = x < bw
    in_right = x > (1.0 - bw)
    in_top = y < bw
    in_bot = y > (1.0 - bw)
    is_h_rail = in_top | in_bot
    is_v_stile = (in_left | in_right) & (~is_h_rail)
    is_frame = is_h_rail | is_v_stile

    # Diagonal cross-brace inside the recessed inner panel
    diag_dist = np.abs(x - y)
    is_diag = (diag_dist < 0.062) & (~is_frame) if diagonal else np.zeros((SIZE, SIZE), dtype=bool)
    # Horizontal mid-batten on olive military crates
    is_mid_bar = (np.abs(y - 0.5) < 0.048) & (~is_frame) if not diagonal else np.zeros((SIZE, SIZE), dtype=bool)

    # Recessed planks inside crate (vertical planks for wood, horizontal slats for olive)
    plank_coord = (x * 8.0) if diagonal else (y * 8.0)
    plank_frac = plank_coord - np.floor(plank_coord)
    plank_id = np.floor(plank_coord).astype(np.int32)
    rng = np.random.default_rng(seed + 53)
    p_tones = rng.uniform(-0.08, 0.08, size=10).astype(np.float32)
    plank_seam = np.clip(1.0 - np.minimum(plank_frac, 1.0 - plank_frac) / 0.055, 0.0, 1.0)
    plank_tone = p_tones[np.clip(plank_id, 0, 9)]

    # Corner metal L-brackets + bolts
    cw = 0.145
    cb = 0.055
    dx_e = np.minimum(x, 1.0 - x)
    dy_e = np.minimum(y, 1.0 - y)
    is_bracket = ((dx_e < cw) & (dy_e < cb)) | ((dy_e < cw) & (dx_e < cb))
    # Rivet dots on brackets
    rivets = np.zeros((SIZE, SIZE), dtype=np.float32)
    for rx in [0.028, 0.105, 0.895, 0.972]:
        for ry in [0.028, 0.105, 0.895, 0.972]:
            if (min(rx, 1.0 - rx) < 0.04) or (min(ry, 1.0 - ry) < 0.04):
                d = np.sqrt((x - rx) ** 2 + (y - ry) ** 2)
                rivets = np.maximum(rivets, np.clip(1.0 - d / 0.014, 0.0, 1.0))

    # Heightfield: frame raised, diagonal/mid bar medium-raised, planks recessed, seams deep
    grain_used = np.where(is_h_rail | ((not diagonal) & (~is_frame)), grain_h, grain_v)
    height = np.full((SIZE, SIZE), 0.38, dtype=np.float32)
    height += 0.09 * (grain_used - 0.5)
    height -= 0.18 * plank_seam * (~is_frame) * (~is_diag) * (~is_mid_bar)
    height = np.where(is_diag | is_mid_bar, 0.64 + 0.08 * (grain_used - 0.5), height)
    height = np.where(is_frame, 0.78 + 0.08 * (grain_used - 0.5), height)
    height = np.where(is_bracket, 0.88 + 0.03 * (wear - 0.5), height)
    height += 0.10 * rivets

    # Soft inner frame shadow AO
    inner_dx = np.minimum(x - bw, (1.0 - bw) - x)
    inner_dy = np.minimum(y - bw, (1.0 - bw) - y)
    inner_d = np.minimum(inner_dx, inner_dy)
    frame_ao = np.where(~is_frame, np.clip(inner_d / 0.045, 0.0, 1.0), 1.0)
    diag_ao = np.where((~is_frame) & (~is_diag), np.clip((diag_dist - 0.062) / 0.032, 0.0, 1.0), 1.0) if diagonal else 1.0

    # Albedo synthesis
    ca = rgb_hex(wood_a)
    cb_col = rgb_hex(wood_b)
    cf = rgb_hex(frame_col)
    cm = rgb_hex(metal_col)
    cs = rgb_hex(stencil_col)

    panel_col = mix(ca[None, None, :], cb_col[None, None, :], np.clip(0.25 + 0.65 * grain_used + plank_tone, 0, 1)[..., None])
    panel_col *= (1.0 - 0.42 * plank_seam)[..., None]
    frame_c = cf[None, None, :] * (0.88 + 0.24 * grain_used)[..., None]
    # Subtle scuffed edges on frame
    edge_wear = np.clip((0.018 - np.minimum(dx_e, dy_e)) / 0.018, 0.0, 1.0) * wear
    frame_c = mix(frame_c, rgb_hex("#cbb38a")[None, None, :], (edge_wear * 0.45)[..., None])

    albedo = np.where((is_frame | is_diag | is_mid_bar)[..., None], frame_c, panel_col)
    # Rough sawn planks. The small shipping mark belongs to the recessed panel.
    saw = fbm_aniso(SIZE, 180, 6, 2, seed + 111) if diagonal else fbm_aniso(SIZE, 7, 154, 2, seed + 111)
    albedo *= (1.0 + .21 * (saw-.5) + .19 * (wear-.5))[..., None]
    lip = np.minimum(inner_dx, inner_dy)
    albedo *= np.where((lip > -.009) & (lip < 0), 1.24, 1.)[..., None]
    albedo *= np.where(is_diag | is_mid_bar, 1.13, 1.)[..., None]
    # Handling marks and varying-width serial bars stencilled into the wood.
    mark = Image.new('L', (SIZE, SIZE))
    ink = ImageDraw.Draw(mark)
    for x0 in [337, 369]:
        ink.polygon([(x0,108),(x0-12,125),(x0-5,125),(x0-5,150),(x0+5,150),(x0+5,125),(x0+12,125)],fill=255)
    ink.rectangle((320,156,386,161), fill=255)
    x0=85
    for w in [4,2,6,3,2,4,7,2,3,5,3,6,3,4]:
        ink.rectangle((x0,377,x0+w,402),fill=255)
        x0 += w+3
    stencil = np.asarray(mark) / 255. * np.clip((wear-.28)*4 + (saw-.5),0,1)
    albedo = mix(albedo, cs[None,None,:], (stencil*.86)[...,None])
    # Metal corner brackets & rivets
    bracket_c = cm[None, None, :] * (0.85 + 0.3 * wear)[..., None]
    albedo = np.where(is_bracket[..., None], bracket_c, albedo)
    albedo = mix(albedo, (cm * 0.65)[None, None, :], (rivets * 0.7)[..., None])

    roughness = np.where(is_bracket, 0.44 + 0.18 * wear, 0.82 + 0.10 * (grain_used - 0.5) + 0.08 * plank_seam)
    ao = np.clip((0.72 + 0.28 * frame_ao) * (0.80 + 0.20 * diag_ao) * (1.0 - 0.28 * plank_seam * (~is_frame)), 0.42, 1.0)
    save_pbr(name, albedo, height, roughness, ao, normal_strength=4.2)


# ---------------------------------------------------------------------------
# 10. Rough weathered scaffolding timber & beams (scaff_wood)
# ---------------------------------------------------------------------------
def gen_scaff_wood() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    grain = fbm_aniso(SIZE, 6, 48, 4, 809)
    fine = fbm_aniso(SIZE, 16, 128, 2, 821)
    plank = (x * 6.0)
    p_frac = plank - np.floor(plank)
    p_id = np.floor(plank).astype(np.int32)
    rng = np.random.default_rng(827)
    p_tones = rng.uniform(-0.10, 0.10, size=8).astype(np.float32)
    seam = np.clip(1.0 - np.minimum(p_frac, 1.0 - p_frac) / 0.045, 0.0, 1.0)

    height = np.clip(0.56 + 0.14 * (grain - 0.5) + 0.06 * (fine - 0.5) - 0.34 * seam, 0.0, 1.0)
    c1 = rgb_hex("#9b7c54")
    c2 = rgb_hex("#765a3a")
    albedo = mix(c2[None, None, :], c1[None, None, :], np.clip(0.35 + 0.65 * grain + p_tones[p_id % 8], 0, 1)[..., None])
    albedo *= (1.0 - 0.48 * seam)[..., None]

    roughness = np.clip(0.86 + 0.08 * seam + 0.06 * (fine - 0.5), 0.74, 0.98)
    ao = np.clip(0.96 - 0.45 * seam, 0.45, 1.0)
    save_pbr("scaff_wood", albedo, height, roughness, ao, normal_strength=4.0)


# ---------------------------------------------------------------------------
# 11. UV-mapped Dust2 Heavy Studded Wooden Double Doors (wood_door)
# ---------------------------------------------------------------------------
def gen_wood_door() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    grain = fbm_aniso(SIZE, 36, 5, 4, 907)
    wear = fbm(SIZE, 8, 3, 919)

    # Vertical heavy planks (6 planks per leaf)
    p = x * 6.0
    pf = p - np.floor(p)
    pid = np.floor(p).astype(np.int32)
    rng = np.random.default_rng(929)
    pt = rng.uniform(-0.08, 0.08, size=8).astype(np.float32)
    seam = np.clip(1.0 - np.minimum(pf, 1.0 - pf) / 0.042, 0.0, 1.0)

    # Thick perimeter frame rails & center rail
    is_frame = (x < 0.085) | (x > 0.915) | (y < 0.065) | (y > 0.935)
    # Two forged iron horizontal strap hinges + rivets
    is_strap = ((np.abs(y - 0.22) < 0.038) | (np.abs(y - 0.78) < 0.038)) & (x > 0.03) & (x < 0.97)
    # Iron lock plate near edge
    is_lock = (x > 0.78) & (x < 0.90) & (y > 0.46) & (y < 0.57)
    is_iron = is_strap | is_lock

    rivets = np.zeros((SIZE, SIZE), dtype=np.float32)
    for ry in [0.22, 0.78]:
        for rx in [0.12, 0.30, 0.50, 0.70, 0.88]:
            d = np.sqrt((x - rx) ** 2 + (y - ry) ** 2)
            rivets = np.maximum(rivets, np.clip(1.0 - d / 0.015, 0.0, 1.0))

    # Bottom dust/splinter weathering
    bot_dust = np.clip((y - 0.82) / 0.18, 0.0, 1.0) * (0.55 + 0.45 * wear)

    height = np.full((SIZE, SIZE), 0.48, dtype=np.float32)
    height += 0.10 * (grain - 0.5) - 0.24 * seam * (~is_frame)
    height = np.where(is_frame, 0.68 + 0.08 * (grain - 0.5), height)
    height = np.where(is_iron, 0.84 + 0.04 * (wear - 0.5), height)
    height += 0.12 * rivets

    c_wood_a = rgb_hex("#6a4a2f")
    c_wood_b = rgb_hex("#4d341f")
    c_iron = rgb_hex("#37322d")
    c_rust = rgb_hex("#5a3b26")
    c_dust = rgb_hex("#a89476")

    wood = mix(c_wood_b[None, None, :], c_wood_a[None, None, :], np.clip(0.32 + 0.65 * grain + pt[pid % 8], 0, 1)[..., None])
    wood *= (1.0 - 0.45 * seam * (~is_frame))[..., None]
    wood = mix(wood, c_dust[None, None, :], (bot_dust * 0.42)[..., None])
    iron = mix(c_iron[None, None, :], c_rust[None, None, :], (wear * 0.55)[..., None])
    albedo = np.where(is_iron[..., None], iron, wood)
    albedo = mix(albedo, rgb_hex("#26221e")[None, None, :], (rivets * 0.65)[..., None])

    roughness = np.where(is_iron, 0.48 + 0.22 * wear, 0.82 + 0.08 * seam + 0.08 * bot_dust)
    ao = np.clip(0.95 - 0.36 * seam * (~is_frame) - 0.12 * bot_dust, 0.46, 1.0)
    save_pbr("wood_door", albedo, height, roughness, ao, normal_strength=4.6)


# ---------------------------------------------------------------------------
# 12. Corrugated Blue Shipping Container Steel (metal_blue)
# ---------------------------------------------------------------------------
def gen_metal_blue() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    # Trapezoidal corrugated shipping-container ribs (16 ribs across tile)
    phase = (x * 16.0) % 1.0
    rib = np.clip(1.0 - np.abs(phase - 0.5) * 4.2, -0.5, 0.5) + 0.5
    streaks = fbm_aniso(SIZE, 20, 3, 4, 1009)
    chip = fbm(SIZE, 16, 4, 1019)
    rust_mask = np.clip((streaks * 0.6 + chip * 0.4 - 0.62) * 3.2, 0.0, 0.85)
    # Top & bottom edge dirt/rust
    height = np.clip(0.20 + 0.66 * rib + 0.06 * (chip - 0.5), 0.0, 1.0)

    c_teal = rgb_hex("#3b6e82")
    c_teal_light = rgb_hex("#4d8499")
    c_rust = rgb_hex("#6a4630")
    albedo = mix(c_teal[None, None, :], c_teal_light[None, None, :], np.clip(0.3 + 0.5 * rib + 0.2 * (streaks - 0.5), 0, 1)[..., None])
    albedo = mix(albedo, c_rust[None, None, :], (rust_mask * 0.72)[..., None])

    roughness = np.clip(0.52 + 0.26 * rust_mask + 0.10 * (1.0 - rib) + 0.08 * (chip - 0.5), 0.38, 0.92)
    ao = np.clip(0.76 + 0.24 * rib - 0.10 * rust_mask, 0.58, 1.0)
    save_pbr("metal_blue", albedo, height, roughness, ao, normal_strength=5.0)


# ---------------------------------------------------------------------------
# 13. UV-mapped Moroccan Shuttered Window (window_shutter)
# ---------------------------------------------------------------------------
def gen_window_shutter() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    grain = fbm_aniso(SIZE, 28, 6, 3, 1103)
    dust = fbm(SIZE, 10, 3, 1109)

    # Outer wooden frame
    outer_frame = (x < 0.07) | (x > 0.93) | (y < 0.06) | (y > 0.94)
    # Left & right louvered wooden shutters (open/half-closed framing central dark window!)
    shutter_l = (x >= 0.07) & (x < 0.28) & (y >= 0.06) & (y <= 0.94)
    shutter_r = (x > 0.72) & (x <= 0.93) & (y >= 0.06) & (y <= 0.94)
    shutter_inner_l = (x >= 0.10) & (x < 0.25) & (y >= 0.10) & (y <= 0.90)
    shutter_inner_r = (x > 0.75) & (x <= 0.90) & (y >= 0.10) & (y <= 0.90)
    shutter_louvers = shutter_inner_l | shutter_inner_r
    louver_wave = (y * 22.0) % 1.0

    # Central dark glass recess with cross mullions & thin iron security bars
    in_glass = (x >= 0.28) & (x <= 0.72) & (y >= 0.06) & (y <= 0.94)
    mullion_v = (np.abs(x - 0.50) < 0.022) & in_glass
    mullion_h = ((np.abs(y - 0.36) < 0.020) | (np.abs(y - 0.66) < 0.020)) & in_glass
    iron_bars = ((np.abs(x - 0.38) < 0.010) | (np.abs(x - 0.62) < 0.010)) & in_glass
    is_mullion = mullion_v | mullion_h

    height = np.full((SIZE, SIZE), 0.18, dtype=np.float32)
    height = np.where(is_mullion, 0.55, height)
    height = np.where(iron_bars, 0.64, height)
    height = np.where(shutter_l | shutter_r, 0.76 + 0.06 * (grain - 0.5), height)
    height = np.where(shutter_louvers, 0.58 + 0.22 * louver_wave, height)
    height = np.where(outer_frame, 0.85 + 0.06 * (grain - 0.5), height)

    # Sun-faded Moroccan blue-teal shutters + dark dusty reflective glass + cedar frame
    c_glass = rgb_hex("#1c242b")
    c_glass_refl = rgb_hex("#354754")
    c_shutter = rgb_hex("#4c6e78")
    c_shutter_dark = rgb_hex("#324d57")
    c_wood = rgb_hex("#6a5039")
    c_iron = rgb_hex("#2a2c2e")

    glass_grad = np.clip(1.0 - y * 0.9 + 0.18 * dust, 0, 1)
    albedo = mix(c_glass[None, None, :], c_glass_refl[None, None, :], (glass_grad * 0.42)[..., None])
    shutter_col = mix(c_shutter_dark[None, None, :], c_shutter[None, None, :], np.clip(0.35 + 0.55 * grain + 0.20 * (dust - 0.5), 0, 1)[..., None])
    louver_col = mix(c_shutter_dark[None, None, :] * 0.78, shutter_col, np.clip(louver_wave * 1.15, 0, 1)[..., None])

    albedo = np.where((shutter_l | shutter_r)[..., None], shutter_col, albedo)
    albedo = np.where(shutter_louvers[..., None], louver_col, albedo)
    albedo = np.where((outer_frame | is_mullion)[..., None], c_wood[None, None, :] * (0.86 + 0.24 * grain)[..., None], albedo)
    albedo = np.where(iron_bars[..., None], c_iron[None, None, :], albedo)

    roughness = np.where(in_glass & (~is_mullion) & (~iron_bars), 0.22 + 0.14 * dust, 0.80 + 0.08 * (grain - 0.5))
    ao = np.where(in_glass, 0.55 + 0.20 * np.clip(np.minimum(x - 0.28, 0.72 - x) / 0.12, 0, 1), 0.92)
    ao = np.where(shutter_louvers, 0.68 + 0.30 * louver_wave, ao)
    save_pbr("window_shutter", albedo, height, roughness, ao, normal_strength=4.0)


# ---------------------------------------------------------------------------
# 14. Moroccan Striped Woven Bazaar Awning (awning)
# ---------------------------------------------------------------------------
def gen_awning() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    weave = 0.5 + 0.25 * np.sin(x * 160.0 * math.tau) + 0.25 * np.sin(y * 160.0 * math.tau)
    fade = fbm(SIZE, 6, 3, 1201)
    # 8 alternating wide sun-faded terracotta & warm cream stripes
    stripe = ((np.floor(x * 8.0).astype(np.int32) % 2) == 0)
    # Soft drape wave along stripes
    drape = 0.5 + 0.5 * np.sin(x * 8.0 * math.tau)

    height = np.clip(0.45 + 0.22 * drape + 0.08 * (weave - 0.5) + 0.08 * (fade - 0.5), 0.0, 1.0)
    c_red = rgb_hex("#a85239")
    c_cream = rgb_hex("#d8c8ad")
    albedo = np.where(stripe[..., None], c_red[None, None, :], c_cream[None, None, :])
    albedo *= (0.90 + 0.16 * fade + 0.04 * (weave - 0.5))[..., None]

    roughness = np.clip(0.92 + 0.05 * (weave - 0.5), 0.84, 0.99)
    ao = np.clip(0.84 + 0.16 * drape, 0.72, 1.0)
    save_pbr("awning", albedo, height, roughness, ao, normal_strength=2.5)


# ---------------------------------------------------------------------------
# 15. Cylinder-UV Ribbed Steel Oil Drums (barrel_red, barrel_blue)
# ---------------------------------------------------------------------------
def _gen_barrel(name: str, paint_hex: str, paint_dark_hex: str, seed: int) -> None:
    # Godot CylinderMesh UV: side covers V in [0..0.5], caps cover V in [0.5..1.0].
    # We map rolling ribs cleanly onto side region (V = 0..0.5) AND rim detail on caps!
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    scuff = fbm(SIZE, 10, 4, seed)
    streak = fbm_aniso(SIZE, 24, 4, 3, seed + 23)

    # Side wall (y < 0.5): rolling hoops at v = 0.165 and v = 0.335, chimes at v = 0.02 & 0.48
    side_v = y * 2.0  # 0..1 on cylinder side
    hoop1 = np.exp(-((side_v - 0.33) / 0.026) ** 2)
    hoop2 = np.exp(-((side_v - 0.67) / 0.026) ** 2)
    chime = np.exp(-((side_v - 0.03) / 0.022) ** 2) + np.exp(-((side_v - 0.97) / 0.022) ** 2)
    rib_side = np.clip(hoop1 + hoop2 + chime, 0.0, 1.0)

    # Cap region (y >= 0.5): concentric top lid rim & subtle metal sheen
    is_side = y < 0.5
    height = np.where(is_side, 0.36 + 0.52 * rib_side + 0.05 * (scuff - 0.5), 0.48 + 0.08 * (scuff - 0.5))

    c_main = rgb_hex(paint_hex)
    c_dark = rgb_hex(paint_dark_hex)
    c_steel = rgb_hex("#76797d")
    c_rust = rgb_hex("#5a3b27")

    albedo = mix(c_dark[None, None, :], c_main[None, None, :], np.clip(0.35 + 0.55 * streak + 0.25 * rib_side, 0, 1)[..., None])
    # Chipped bare metal on raised rolling hoops + subtle rust scuffs
    chip = np.clip((rib_side * 0.75 + scuff * 0.55 - 0.85) * 3.5, 0.0, 0.85) * is_side
    rust = np.clip((scuff * 0.65 + (1.0 - streak) * 0.35 - 0.68) * 3.2, 0.0, 0.7)
    albedo = mix(albedo, c_steel[None, None, :], chip[..., None])
    albedo = mix(albedo, c_rust[None, None, :], (rust * 0.65)[..., None])
    # Subtle dark industrial band around mid-belly
    belly = is_side & (side_v > 0.43) & (side_v < 0.57)
    albedo = np.where(belly[..., None], albedo * 0.86, albedo)

    roughness = np.clip(0.52 - 0.22 * chip + 0.28 * rust + 0.12 * (scuff - 0.5), 0.26, 0.92)
    ao = np.clip(0.92 - 0.14 * np.abs(np.roll(rib_side, 3, axis=0) - rib_side) * is_side - 0.12 * rust, 0.62, 1.0)
    save_pbr(name, albedo, height, roughness, ao, normal_strength=4.8)


# ---------------------------------------------------------------------------
# 16. Weathered Spray-Paint Site Stencils & Directional Graffiti (RGBA)
# ---------------------------------------------------------------------------
def _load_bold_font(size_px: int):
    for cand in [
        "C:/Windows/Fonts/arialbd.ttf",
        "C:/Windows/Fonts/impact.ttf",
        "C:/Windows/Fonts/bahnschrift.ttf",
        "C:/Windows/Fonts/seguisb.ttf",
    ]:
        if Path(cand).is_file():
            return ImageFont.truetype(cand, size_px)
    return ImageFont.load_default()


def _weather_stencil(img: Image.Image, seed: int) -> Image.Image:
    """Apply authentic desert spray-paint weathering, soft edge bleed, and chipped speckle alpha."""
    arr = np.asarray(img, dtype=np.float32) / 255.0
    h, w, _ = arr.shape
    # Soft overspray halo
    soft = np.asarray(img.filter(ImageFilter.GaussianBlur(radius=3.5)), dtype=np.float32) / 255.0
    alpha = np.maximum(arr[..., 3], soft[..., 3] * 0.35)
    rgb = np.where(arr[..., 3:4] > 0.1, arr[..., :3], soft[..., :3])

    # Procedural plaster flake-off mask
    n_big = fbm(max(w, h), 10, 4, seed)[:h, :w]
    n_speck = tile_noise(max(w, h), 128, seed + 71)[:h, :w]
    wear = np.clip((n_big * 0.72 + n_speck * 0.28 - 0.26) / 0.35, 0.0, 1.0)
    alpha = np.clip(alpha * (0.35 + 0.65 * wear) * (0.82 + 0.18 * n_speck), 0.0, 0.92)
    # Subtle tone variation in paint
    rgb = np.clip(rgb * (0.86 + 0.22 * n_big)[..., None], 0.0, 1.0)
    out = np.concatenate([rgb, alpha[..., None]], axis=-1)
    return Image.fromarray(np.clip(out * 255.0, 0, 255).astype(np.uint8), mode="RGBA")


def _draw_arrow(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int, col: tuple, thick: int = 16, head: int = 38) -> None:
    ang = math.atan2(y1 - y0, x1 - x0)
    draw.line([(x0, y0), (x1-head*.65*math.cos(ang), y1-head*.65*math.sin(ang))], fill=col, width=thick)
    p1 = (x1 - head * math.cos(ang - 0.55), y1 - head * math.sin(ang - 0.55))
    p2 = (x1 - head * math.cos(ang + 0.55), y1 - head * math.sin(ang + 0.55))
    draw.polygon([(x1, y1), p1, p2], fill=col)


def gen_stencils() -> None:
    """Pack all 7 weathered spray-paint stencils into ONE 1024x1024 RGBA atlas (1 draw call total!)."""
    red = (168, 44, 28, 245)
    dark_red = (138, 36, 24, 235)
    atlas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))

    # 1. Site A bold boxed stencil -> (0, 0, 256, 256)
    im = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([58, 58, 454, 454], outline=red, width=22)
    f_big = _load_bold_font(310)
    d.text((256, 258), "A", fill=red, font=f_big, anchor="mm")
    atlas.paste(_weather_stencil(im, 2001).resize((256, 256), Image.Resampling.LANCZOS), (0, 0))

    # 2. Site B bold boxed stencil -> (256, 0, 512, 256)
    im = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([58, 58, 454, 454], outline=red, width=22)
    d.text((256, 258), "B", fill=red, font=f_big, anchor="mm")
    atlas.paste(_weather_stencil(im, 2011).resize((256, 256), Image.Resampling.LANCZOS), (256, 0))

    # 3. Iconic GOOSE wall graffiti -> (512, 0, 1024, 256)
    im = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    f_g = _load_bold_font(124)
    d.text((256, 118), "GOOSE", fill=dark_red, font=f_g, anchor="mm")
    d.line([(54, 194), (458, 186)], fill=dark_red, width=14)
    atlas.paste(_weather_stencil(im, 2021), (512, 0))

    # Enamel navigation plaques: one bold station letter and a high-contrast
    # arrow, with a cream border, mounting bolts and weathered paint.
    for i, (zone, label, direction, tint) in enumerate([
        ('A', 'LONG', 'right', (137,55,40)),
        ('B', 'TUNNELS', 'left', (19,74,82)),
        ('A', 'SITE', 'right', (137,55,40)),
        ('A', 'SHORT', 'right', (137,55,40)),
    ]):
        im = Image.new("RGBA", (512, 256))
        d = ImageDraw.Draw(im)
        milk = (244,225,184)
        d.rounded_rectangle((5,10,507,246),radius=15,fill=(40,37,33))
        d.rounded_rectangle((9,14,503,240),radius=12,fill=tint,outline=milk,width=6)
        for px in [25,487]:
            for py in [31,221]:
                d.ellipse((px-4,py-4,px+4,py+4), fill=(164,157,133))
        x = 397 if direction=='left' else 110
        d.rectangle((x-68,45,x+68,208), fill=milk)
        d.text((x,124),zone,font=_load_bold_font(148),anchor="mm",fill=tint)
        m = 178 if direction=='left' else 333
        d.text((m,87),label,font=_load_bold_font(54 if len(label)>5 else 72),anchor="mm",fill=milk)
        step = -111 if direction=='left' else 111
        _draw_arrow(d,m-step,167,m+step,167,milk,thick=16,head=53)
        # Keep the sign opaque enough to read at the other end of the street.
        color = np.array(im)
        worn = np.asarray(_weather_stencil(im,2101+i))
        color[:,:,:3] = worn[:,:,:3]
        color[:,:,3] = np.clip(color[:,:,3]*.83 + worn[:,:,3]*.17, 0, 255).astype(np.uint8)
        atlas.paste(Image.fromarray(color), ((i % 2)*512, 256 + (i//2)*256))

    atlas.save(OUT_DIR / "stencils_atlas.png", optimize=True)


def gen_climate() -> None:
    """Tileable low-frequency wear field shared by walls, paving and the sky."""
    shape = fbm(SIZE, 5, 7, 2350, .61)
    flakes = fbm(SIZE, 21, 5, 2352, .72)
    streaks = fbm_aniso(SIZE, 39, 4, 4, 2354, .64)
    climate = np.stack((shape, flakes, streaks), axis=2)
    Image.fromarray(np.clip(128 + (climate - .5)*398, 0, 255).astype(np.uint8)).save(OUT_DIR / 'climate.png')


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    gen_climate()
    gen_sand_floor()
    gen_asphalt_road()
    gen_cobble()
    gen_tunnel_floor()
    gen_sandstone()
    gen_plaster()
    gen_stone_trim()
    _gen_crate("crate_wood", "#b8935c", "#8f6c3d", "#74522e", "#3d3a36", "#3d2f22", diagonal=True, seed=751)
    _gen_crate("crate_olive", "#62714d", "#485438", "#3e4931", "#3a3d38", "#c8bf9b", diagonal=False, seed=769)
    gen_scaff_wood()
    gen_wood_door()
    gen_metal_blue()
    gen_window_shutter()
    gen_awning()
    _gen_barrel("barrel_red", "#a83d2c", "#7c2a1e", seed=1301)
    _gen_barrel("barrel_blue", "#39617e", "#264359", seed=1319)
    gen_stencils()
    files = sorted(OUT_DIR.glob("*.png"))
    total_kb = sum(f.stat().st_size for f in files) / 1024.0
    print(f"Generated {len(files)} Dust2 textures in {OUT_DIR} ({total_kb:.1f} KB)")


if __name__ == "__main__":
    main()
