"""Offline authoring for the Angleline training yards. Run with NumPy and Pillow.
All inputs including the condensed lettering are constructed here. No font files.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent
N = 512
Y, X = np.mgrid[:N, :N].astype(np.float32) + 0.5
RNG = np.random.default_rng(3061)


def field(w, h=None):
    """Periodic, smoothed unit-variance value noise, optionally anisotropic."""
    h = h or w
    grid = RNG.normal(size=(h, w)).astype(np.float32)
    fx, ix = np.modf(X * w / N)
    fy, iy = np.modf(Y * h / N)
    ix, iy = ix.astype(int), iy.astype(int)
    jx, jy = (ix + 1) % w, (iy + 1) % h
    fx, fy = fx*fx*(3-2*fx), fy*fy*(3-2*fy)
    a = grid[iy, ix] * (1-fx) + grid[iy, jx] * fx
    b = grid[jy, ix] * (1-fx) + grid[jy, jx] * fx
    c = a * (1-fy) + b * fy
    return (c-c.mean()) / c.std()


def fade(lo, hi, a):
    v = np.clip((a-lo)/(hi-lo), 0, 1)
    return v*v*(3-2*v)


def pack(name, tone, relief, detail):
    """Single linear RGB sample: RG = signed tangent slopes, B = reflectance."""
    def slope(axis):
        return 0.5 + (np.roll(relief, 1, axis) - np.roll(relief, -1, axis)) * detail
    data = np.stack([slope(1), slope(0), tone], axis=-1)
    Image.fromarray((np.clip(data, 0, 1)*255 + .5).astype(np.uint8)).save(OUT/(name+'.png'))


def concrete(wall):
    tones = field(3)*.030 + field(9)*.025 + field(27)*.022 + field(78)*.020
    fine = field(230)
    grain = field(N)
    # Sand pockets in the cement, exposed aggregate and interrupted form joints.
    pits = fade(1.95, 3., fine*.80 + grain*.52 + field(20)*.23)
    grit = grain*.033 + fine*.033 - pits*.19
    dx = np.abs((X+128) % 256-128)
    dy = np.abs((Y+128) % 256-128)
    seam = np.minimum(dx, dy)
    chip = fade(.6, 2., field(92)*.64 + field(155)*.48 + grain*.21)
    width = 1.1 if wall else 1.55
    line = 1.-fade(.48, width+chip*3., seam)
    shoulder = 1.-fade(.9, 4.+chip*7., seam)
    edge = 1.-fade(1, 23, seam)
    tone = .866 + tones + grit - line*.33 - shoulder*.074 - edge*.039
    relief = tones + grit*.65 - line*.40 - shoulder*.13
    if wall:
        # Dark cone-tie scars at the corners of the precast slabs and rain run-off.
        x, y = X % 256, Y % 256
        scars = np.hypot(np.abs(x-128)-101, np.abs(y-128)-100)
        hole = 1.-fade(2.25, 3.9, scars)
        bead = 1.-fade(.15, 1.35, np.abs(scars-3.7))
        tone += field(110, 4)*.018 + field(43, 4)*.026 - hole*.37 + bead*.058
        relief += bead*.13 - hole*.33
        pack('precast', tone, relief, .46)
    else:
        # Offset damp patches and a little rubber transfer. Keep the central
        # aiming lane quiet even when the camera sees many texture periods.
        damp = fade(.6, 1.7, field(4)*.7 + field(26)*.32 + fine*.15)
        rubbed = fade(1.5, 2.25, field(180, 6) + field(9, 9)*.57)
        pack('pavement', tone - damp*.038 - rubbed*.028, relief + fine*.02, .43)


def steel():
    # Upright standing seams, washers and fine chips in the enamel.
    x, y = (X+28) % 128, (Y+13) % 256
    d = np.abs(x-64)
    seam = 1.-fade(.65, 1.8, d)
    crease = 1.-fade(1.15, 4.1, d)
    r = np.hypot(d-8.5, np.abs(y-128)-95)
    head = 1.-fade(2., 3.5, r)
    washer = 1.-fade(2., 4.75, r)
    wear = fade(2.1, 2.9, field(380) + field(28)*.28)
    paint = field(4)*.026 + field(29)*.011 + field(129, 7)*.017 + field(N)*.019
    tone = .87 + paint - seam*.43 - crease*.095 + wear*.067 - washer*.32 + head*.40
    relief = paint*.69 - seam*.34 - crease*.18 + head*.33 - wear*.12
    pack("enamel", tone, relief, .53)


def target():
    # Printed front face. The four axis marks bracket the old 14% bullseye.
    x, y = (X-256)/256, (Y-256)/256
    r, a = np.hypot(x,y), np.arctan2(y,x)
    colour = np.zeros((N, N, 3))
    def paint(mask, hex_color):
        colour[mask] = tuple(bytes.fromhex(hex_color))
    dark, orange, ivory = '142832', 'ed591e', 'e1e3ce'
    for width, value in [(2,dark),(.983,'95a59c'),(.957,dark),(.889,orange),
                         (.606,dark),(.582,ivory),(.425,dark),(.380,'1c484f'),(.14,ivory)]:
        paint(r < width, value)
    paint((np.abs(np.sin(a*16))<.09) & (r>.807) & (r<.88), dark)
    paint((np.minimum(np.abs(x),np.abs(y))<.016) & (r>.217) & (r<.40), ivory)
    paint((np.minimum(np.abs(x),np.abs(y))<.010) & (r>.42) & (r<.58), dark)
    paint(np.hypot(np.abs(x)-.652,np.abs(y)-.652)<.017, '809691')
    weather = field(12)*2 + field(70)*2 + field(N)*3
    Image.fromarray(np.clip(colour+weather[:,:,None],0,255).astype(np.uint8)).save(OUT/'plate.png')


def type_sheet():
    # Original single-stroke yard stencil. Each two-character point has
    # coordinates x in 0..6 and y in 0..10 (A). A space lifts the pen.
    strokes = {
        "A":"0A306A 1656", "B":"005061645505 5566695A0A00",
        "C":"6261501001091A5A6968", "D":"004062684A0A00", "E":"60000A6A 0555",
        "F":"60000A 0555", "G":"6261501001091A5A696535", "H":"000A 606A 0565",
        "I":"1050 303A 1A5A", "J":"60695A1A0907", "K":"000A 6007 246A",
        "L":"000A6A", "M":"0A0036606A", "N":"0A006A60", "O":"105061695A1A090110",
        "P":"0A005061645505", "Q":"105061695A1A090110 376A", "R":"0A005061645505 356A",
        "S":"6261501001041566695A1A0908", "T":"0060 303A", "U":"00091A5A6960",
        "V":"003A60", "W":"000A356A60", "X":"006A 0A60", "Y":"003560 353A",
        "Z":"00600A6A", "0":"105061695A1A090110", "1":"1230404A 2A6A",
        "2":"0201105061640A6A", "3":"0060355566695A0A", "4":"400666 545A",
        "5":"6000055566695A0A", "6":"601001091A5A69665505", "7":"00602A",
        "8":"105061645515040110 1506091A5A696655", "9":"0A5A696150100104155564",
        "/":"0A60", "-":"0565", "<":"510559", ">":"116519",
        "+":"0565 3238", ":":"3222 3828",
    }
    alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/-<>+:'
    size = 128
    sheet = Image.new('L',(8*size, 6*size))
    brush = ImageDraw.Draw(sheet)
    for i, char in enumerate(alphabet):
        for path in strokes[char].split():
            pts = [(i%8*size+28+12*int(x,16), i//8*size+14+10*int(y,16))
                   for x,y in zip(path[::2],path[1::2])]
            brush.line(pts, fill=255, width=18, joint='curve')
            for x,y in pts[1:-1]:
                brush.ellipse((x-8,y-8,x+8,y+8), fill=255)
            if pts[0] == pts[-1]:
                x,y = pts[0]
                brush.ellipse((x-8,y-8,x+8,y+8), fill=255)
    sheet.save(OUT/'wayfinding.png')


if __name__ == '__main__':
    concrete(False)
    concrete(True)
    steel()
    target()
    type_sheet()
