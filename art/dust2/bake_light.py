"""Bake ambient contact and the pools of light from the actual ceiling fixtures.

Run from the Godot project root after importing, e.g.
python art/dust2/bake_light.py ../角线试玩/.toolchain/Godot_v4.6.1-stable_win64_console.exe
Then reimport both lossless data textures. No scene, physics or editor changes.
"""
from pathlib import Path
import sys, os, json, tempfile, subprocess
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
# Sample the map's own transforms, including rotated doors, sloped floors and trim.
DRIVER = r"""
extends SceneTree
func _initialize():
    bake.call_deferred()
func unpack(t: Transform3D):
    var values := PackedFloat32Array()
    for v in [t.origin, t.basis.x, t.basis.y, t.basis.z]:
        values.append_array([v.x, v.y, v.z])
    return values
func bake():
    var w = load("res://dust2_world.gd").new()
    root.add_child(w)
    var data := {}
    for k in w._boxes:
        var boxes: Array = w._boxes[k]
        if boxes.size() > 0:
            data[k] = [hash(boxes), boxes.map(unpack)]
    for k in w._cylinders:
        if w._cylinders[k].size():
            data["drum_" + k] = [0, w._cylinders[k].map(unpack)]
    data["vehicles"] = [0, []]
    for car in w._cars:
        var t: Transform3D = car.xf
        data.vehicles[1].append(unpack(Transform3D(t.basis.scaled_local(Vector3(4.12, 0.91, 1.78)), t.origin + Vector3.UP * 0.51)))
    var f = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
    f.store_string(JSON.stringify(data, "", false, true))
    f.close()
    quit()
"""
RECEIVE = {'sand_floor', 'asphalt_road', 'cobble', 'tunnel_floor', 'sandstone',
           'plaster', 'plaster_warm', 'plaster_pale', 'stone_trim', 'stone_trim_flat',
           'crate_wood', 'crate_olive', 'wood_door', 'scaff_wood', 'metal_blue', 'tunnel_liner'}
IGNORE = {'road_marking', 'site_paint', 'lamp', 'skyline', 'metal_rust'}
# Face order and UV orientation are shared with light.gdshaderinc. Bilinear filtering
# with at least a one-texel gutter. (0,0) is the neutral fallback for new geometry.
AXES = [(2, 1), (0, 2), (0, 1)]
SIZE = 2048


def snapshot(engine):
    with tempfile.TemporaryDirectory(dir=ROOT / '.toolchain') as tmp:
        driver = Path(tmp) / 'export.gd'
        target = Path(tmp) / 'xf.json'
        driver.write_text(DRIVER, encoding='utf8')
        subprocess.run([engine, '--headless', '--quit-after', '4', '--path', str(ROOT), '--script', str(driver), '--', str(target)],
                       env=dict(os.environ, APPDATA=tmp), timeout=35, check=True)
        return json.loads(target.read_text())


def bake(scene):
    starts = {}
    boxes, receivers, lamps = [], [], []
    for mat, (checksum, shapes) in scene.items():
        if mat in RECEIVE:
            starts[mat] = (len(receivers) + 1, len(shapes), checksum)
        for xf in shapes:
            if mat == 'lamp':
                lamps.append(xf[:3])
            if mat in IGNORE:
                continue
            if mat in RECEIVE:
                receivers.append(len(boxes))
            boxes.append((mat, xf))

    transforms = np.array([x for k, x in boxes], np.float32).reshape(-1, 4, 3)
    center, axes = transforms[:, 0], transforms[:, 1:]
    length = np.linalg.norm(axes, axis=2)
    lower = center - np.abs(axes).sum(axis=1) * .5
    upper = 2 * center - lower
    direction = axes / length[:, :, None]
    half = length * .5
    drums = [k.startswith('drum_') for k, x in boxes]
    lights = np.array(lamps, np.float32)
    # Reject tiny decoration as an occluder from a distance.
    radius = np.minimum(1.45, np.sort(length, axis=1)[:, 1] * .88 + .075)
    faces = []
    flat = np.array([name in {'sand_floor','cobble','asphalt_road','tunnel_floor'} for name,_ in boxes])
    for slot, i in enumerate(receivers, 1):
        for face in range(6):
            axis = face // 2
            u, v = AXES[axis]
            normal = direction[i, axis] * (1 if face % 2 == 0 else -1)
            origin = center[i] + normal * half[i, axis]
            ext = (abs(axes[i, u]) + abs(axes[i, v])) * .5
            if origin[1] + ext[1] < -5 or origin[1] - ext[1] > 12:
                continue
            # Skip surfaces outside the playable volume and back faces under streets.
            if normal[1] < -.96 and origin[1] < -3.25:
                continue
            if np.any(np.abs(origin[[0,2]]) - ext[[0,2]] > 58):
                continue
            reach = (np.abs(axes @ normal).sum(axis=1) * .5 + (center - origin) @ normal)
            mask = (reach > .014) & ((lower - radius[:, None]) < (origin + ext)).all(1)
            mask &= ((upper + radius[:, None]) > (origin - ext)).all(1)
            # Neighbouring road and ramp surfaces form a continuous walking
            # plane. A shallow change in grade is not an occluding wall.
            if normal[1] > .85:
                near_parallel = (direction[:,1] @ normal > .886)
                y_edge = (center + axes[:,1]*.5 - origin) @ normal
                mask &= ~(near_parallel & flat & (y_edge < .3 + .23 * np.maximum(length[:,0],length[:,2])))
            mask[i] = False
            near = np.flatnonzero(mask)
            fixtures = lights[(np.linalg.norm(np.maximum(abs(lights-origin)-ext, 0), axis=1) < 6.4)
                              & ((lights - origin) @ normal > .005)]
            if not len(near) and not len(fixtures):
                continue
            faces.append((slot, face, i, origin, normal, u, v, near, fixtures))

    def pack(density):
        rects = []
        for idx, (_, face, i, *_) in enumerate(faces):
            u, v = AXES[face // 2]
            w, h = np.maximum(3, np.ceil(length[i, [u,v]] * density).astype(int) + 1)
            rects.append((h, w, idx))
        x, y, row, layout = 1, 1, 0, []
        for h, w, idx in sorted(rects, reverse=True):
            if x + w + 1 > SIZE:
                y += row + 1
                row, x = 0, 1
            if y + h + 1 > SIZE: return None
            layout.append((idx, x, y, w, h))
            x, row = x + w + 1, max(row, h)
        return layout

    for density in range(12, 4, -1):
        layout = pack(density)
        if layout is not None:
            break
    if layout is None: raise RuntimeError("Light atlas overflow")
    print(f'{len(boxes)} objects, {len(receivers)} receivers, {len(faces)} faces, {density} texels/m, {len(lights)} fixtures')
    atlas = np.full((SIZE, SIZE), 128, np.uint8)
    lookup = np.zeros((len(receivers) + 1, 12, 4), np.uint8)
    for idx, x, y, w, h in layout:
        slot, face, i, origin, normal, u, v, near, fixtures = faces[idx]
        # OBB closest-point falloff on the front side of the face. Distances
        # are evaluated in metres, independent of texel density / object scale.
        pu = np.linspace(-.5, .5, w, dtype=np.float32)[None,:,None] * axes[i,u]
        pv = np.linspace(-.5, .5, h, dtype=np.float32)[:,None,None] * axes[i,v]
        p = (origin + pu + pv).reshape(-1,3)
        occlusion = np.zeros(len(p), np.float32)
        for j in near:
            a = (p - center[j]) @ direction[j].T
            if drums[j]:
                dx = np.maximum(0, np.hypot(a[:,0], a[:,2]) - half[j,0])
                dy = np.maximum(0, np.abs(a[:,1]) - half[j,1])
                d = np.hypot(dx, dy)
            else:
                diff = np.maximum(0, abs(a) - half[j])
                d = np.sqrt(np.einsum('ij,ij->i', diff, diff))
            rise = (center[j]-origin) @ normal + .5 * abs(axes[j] @ normal).sum()
            # Very shallow moldings cast only a narrow pencil of shade.
            r = min(radius[j], rise * 1.8)
            ao = np.maximum(1-d/r, 0) ** 2 * (.16 + .27 * np.exp(-d/.16))
            occlusion = np.maximum(occlusion, ao * min(1, .3 + rise * 3.2))
        gain = 1 - occlusion
        for lamp in fixtures:
            d = p - lamp
            # Restrict light to the fixture's own bay. Warm pools have wider
            # penumbrae on the floor than on nearby high walls.
            delta = np.maximum(-d[:,1], 0)
            radial = (d[:,0]**2 + d[:,2]**2) / (1.48 + .54*delta)**2
            cone = np.maximum(0, 1 - radial) ** 2
            distance = np.maximum(0, 1 - (delta/6.4)**2)
            gain += (1.2 * cone * distance * (d[:,1] < .25)) * (1-occlusion)
        atlas[y:y+h,x:x+w] = np.clip(np.rint(128*gain),0,255).astype(np.uint8).reshape(h,w)
        for k,(a,b) in enumerate([(x,y),(w-1,h-1)]):
            lookup[slot,face*2+k] = [a//256, a%256, b//256, b%256]
    Image.fromarray(atlas).save(HERE/'textures'/'courtyard_light.png', optimize=True)
    Image.fromarray(lookup).save(HERE/'textures'/'courtyard_uv.png', optimize=True)
    lines = ['# Generated by bake_light.py. (First atlas row, count, transform hash.)', 'extends RefCounted', '', 'const SPANS := {']
    for key, (start,count,checksum) in starts.items():
        lines.append(f'\t"{key}": [{start}, {count}, {checksum}],')
    (HERE/'courtyard_layout.gd').write_text('\n'.join(lines+['}', '']), encoding='utf8')


if __name__ == '__main__':
    bake(snapshot(sys.argv[1]))
