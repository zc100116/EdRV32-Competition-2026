#!/usr/bin/env python3
# File: tex_cache_study.py
# Spec: gpu-v2-spec 2.2, 2.8, 2.11; T-TEXCACHE capacity experiment.
# Description: Seeded tile-order texture traces and RTL-address cache replay.
#              Host-only traffic model; no depth rejection or RTL changes.
# Clock domain: none (150 MHz used only for the reported time bound).
"""Run all scenes, or select one with --scene; --smoke runs a small S3."""
import argparse
from array import array
from dataclasses import dataclass
import json
import math
from pathlib import Path
import platform
import random
import subprocess
import time


SEED = 20261203
CONFIGS = (("DM16", 64, 1), ("DM32", 128, 1), ("DM64", 256, 1),
           ("2way32", 64, 2), ("2way64", 128, 2), ("DM128", 512, 1))
SCENES = ("S1", "S2", "S2-720", "S3", "S3b", "S4", "S5")


def wrap(index, size, mode):
    if mode == "REPEAT":
        return index % size
    if mode == "MIRRORED_REPEAT":
        index %= size * 2
        return index if index < size else size * 2 - 1 - index
    return min(size - 1, max(0, index))


@dataclass
class Texture:
    width: int
    height: int
    size: int
    base: int
    minimum: str = "LINEAR_MIPMAP_NEAREST"
    maximum: str = "LINEAR"
    mode: str = "REPEAT"
    linear: bool = False
    mip: bool = True
    pitch: int = 0

    def __post_init__(self):
        self.pitch = self.pitch or self.width * self.size
        self.levels = []
        self.maps = {}
        base = self.base
        count = max(self.width, self.height).bit_length() if self.mip else 1
        for level in range(count):
            w, h = max(1, self.width >> level), max(1, self.height >> level)
            self.levels.append((w, h, base))
            bw, bh = (4 if self.size == 4 else 8), (8 if self.size == 1 else 4)
            base += ((w + bw - 1) // bw) * ((h + bh - 1) // bh) * 64
        self.end = base if not self.linear else self.base + self.pitch * self.height

    def mapping(self, level, unit):
        key = level, unit
        if key in self.maps:
            return self.maps[key]
        w, h, base = self.levels[level]
        result = array("Q")
        code = {1: 0, 2: 1, 4: 2}[self.size]
        bwl, bhl = (2 if self.size == 4 else 3), (3 if self.size == 1 else 2)
        rows_log2 = max(0, w.bit_length() - 1 - bwl)
        hy = ((level & 3) << 2) | (unit << 1) | ((level >> 2 ^ level >> 3) & 1)
        for y in range(h):
            for x in range(w):
                if self.linear:
                    addr = self.base + y * self.pitch + x * self.size
                    line = addr >> 5
                    bank = ((y & 1) << 1) | (line & 1)
                    index = ((((y >> 1) & 15) ^ (unit << 1)) << 4)
                    index |= (addr >> 6) & 15
                    index |= ((y >> 5) & 1) << 8
                else:
                    bx, by = x >> bwl, y >> bhl
                    line = ((base >> 6) + ((by << rows_log2) | bx)) << 1
                    bank = ((by & 1) << 1) | (bx & 1)
                    index = ((((by >> 1) & 15) ^ hy) << 4)
                    index |= ((bx >> 1) & 15) ^ ((self.base >> 10) & 15)
                    index |= ((by >> 5) & 1) << 8
                tag = (int(self.linear) << 29) | (code << 27) | line
                result.append(tag | (index << 30) | (bank << 39))
        self.maps[key] = result
        return result

    def select(self, lod):
        c = 0.5 if self.maximum == "LINEAR" and self.minimum in (
            "NEAREST_MIPMAP_NEAREST", "NEAREST_MIPMAP_LINEAR") else 0.0
        if lod <= c:
            return ((0, self.maximum == "LINEAR"),)
        filtering = self.minimum.split("_")[0] == "LINEAR"
        if "_MIPMAP_" not in self.minimum:
            return ((0, filtering),)
        lod = min(len(self.levels) - 1, max(0.0, lod))
        if self.minimum.endswith("_NEAREST"):
            return ((max(0, math.ceil(lod + 0.5) - 1), filtering),)
        level = int(lod)
        return ((level, filtering), (min(len(self.levels) - 1, level + 1), filtering))

    def taps(self, u, v, level, filtering, unit):
        w, h, _ = self.levels[level]
        table = self.mapping(level, unit)
        x = math.floor(u * w - (0.5 if filtering else 0.0))
        y = math.floor(v * h - (0.5 if filtering else 0.0))
        xs = (wrap(x, w, self.mode), wrap(x + 1, w, self.mode)) if filtering else (
            wrap(x, w, self.mode),)
        ys = (wrap(y, h, self.mode), wrap(y + 1, h, self.mode)) if filtering else (
            wrap(y, h, self.mode),)
        return tuple(dict.fromkeys(table[yy * w + xx] for yy in ys for xx in xs))


class Scene:
    def __init__(self, name, width, height):
        self.name, self.width, self.height = name, width, height
        self.rng = random.Random(SEED)
        self.primitives = []
        self.textures = []
        self.base = 0x10000000
        self.parameters = {}

    def texture(self, w, h, size, **kwargs):
        tex = Texture(w, h, size, self.base, **kwargs)
        self.base = (tex.end + 63) & ~63
        self.textures.append(tex)
        return tex

    def rect(self, x, y, w, h, tex, sx=0, sy=0, filtering=False):
        self.primitives.append(("rect", (x, y, x + w, y + h), tex, sx, sy, filtering))

    def project(self, p):
        x, y, z = p
        scale = self.width / 640
        return (self.width / 2 + 420 * scale * x / z,
                90 * scale + 420 * scale * (4 - y) / z, 1 / z)

    def surface(self, corners, nu, nv, bindings, uv):
        # Bilinear world-space patch; perspective interpolation is done during rasterization.
        def vertex(a, b):
            weights = ((1-a)*(1-b), a*(1-b), a*b, (1-a)*b)
            p = tuple(sum(weights[i] * corners[i][j] for i in range(4)) for j in range(3))
            return (*self.project(p), tuple((u0 + a*du, v0 + b*dv)
                                            for u0, v0, du, dv in uv))
        for j in range(nv):
            for i in range(nu):
                v = (vertex(i/nu, j/nv), vertex((i+1)/nu, j/nv),
                     vertex((i+1)/nu, (j+1)/nv), vertex(i/nu, (j+1)/nv))
                for ids in ((0, 1, 2), (0, 2, 3)):
                    verts = tuple(v[k] for k in ids)
                    xs, ys = [p[0] for p in verts], [p[1] for p in verts]
                    bbox = (math.floor(min(xs)), math.floor(min(ys)),
                            math.ceil(max(xs)), math.ceil(max(ys)))
                    self.primitives.append(("tri", bbox, bindings, verts))


def s1(scene):
    ground = scene.texture(512, 512, 2)
    boxes = [scene.texture(256, 256, 2) for _ in range(16)]
    scene.surface(((-45, 0, 3), (45, 0, 3), (45, 0, 100), (-45, 0, 100)),
                  50, 56, (ground,), ((0, 0, 90, 97),))
    rng = scene.rng
    for _ in range(300):
        z = rng.uniform(5, 85)
        x = rng.uniform(-0.72, 0.72) * z
        width = rng.uniform(8, 34) * 0.8 * z / 420
        height = rng.uniform(10, 50) * z / 420
        depth = width * rng.uniform(0.5, 1.5)
        x0, x1, z0, z1 = x-width/2, x+width/2, z, z+depth
        vertices = ((x0, 0, z0), (x1, 0, z0), (x1, height, z0), (x0, height, z0),
                    (x0, 0, z1), (x1, 0, z1), (x1, height, z1), (x0, height, z1))
        tex = rng.choice(boxes)
        for face in ((0, 1, 2, 3), (5, 4, 7, 6), (4, 0, 3, 7),
                     (1, 5, 6, 2), (3, 2, 6, 7), (4, 5, 1, 0)):
            scene.surface(tuple(vertices[k] for k in face), 2, 2, (tex,), ((0, 0, 1, 1),))
    rng.shuffle(scene.primitives)
    scene.parameters.update(boxes=300, ground_grid=[50, 56], face_grid=[2, 2],
                            box_z=[5, 85], box_projected_width=[6.4, 27.2],
                            box_projected_height=[10, 50], ground_repeat=[90, 97],
                            submission="all 20000 triangles shuffled; all six box faces")


def s2(scene):
    rng = scene.rng
    bases = [scene.texture(w, h, 4) for w, h in ((64, 64), (128, 64),
                                               (128, 128), (256, 128)) for _ in range(10)]
    lights = [scene.texture(128, 128, 1, minimum="LINEAR", mode="CLAMP_TO_EDGE",
                            mip=False) for _ in range(12)]
    for i in range(25):
        z0, z1 = 2 + i*2, 8 + i*2
        half = rng.uniform(4, 8)
        floor, ceiling = 0, 8
        surfaces = (((-half, floor, z0), (half, floor, z0),
                     (half, floor, z1), (-half, floor, z1)),
                    ((-half, ceiling, z1), (half, ceiling, z1),
                     (half, ceiling, z0), (-half, ceiling, z0)),
                    ((-half, floor, z1), (-half, floor, z0),
                     (-half, ceiling, z0), (-half, ceiling, z1)),
                    ((half, floor, z0), (half, floor, z1),
                     (half, ceiling, z1), (half, ceiling, z0)))
        for j, corners in enumerate(surfaces):
            tex = bases[(i*4+j) % 40]
            # World units: one base repeat per 64 units, one lightmap texel per 16.
            du = 32 * math.dist(corners[0], corners[1])
            dv = 32 * math.dist(corners[1], corners[2])
            cell = i*4+j
            slot = cell % 9
            lx, ly = (slot % 3)*40+2, (slot//3)*40+2
            scene.surface(corners, 5, 5, (tex, lights[cell//9]),
                          ((0, 0, du/64, dv/64),
                           (lx/128, ly/128, du/(16*128), dv/(16*128))))
    scene.parameters.update(corridor_sections=25, section_near="2+2*i", section_depth=6,
                            half_width=[4, 8], ceiling=8, surface_grid=[5, 5],
                            base_world_repeat=64, lightmap_world_units_per_texel=16,
                            world_units_per_projection_unit=32,
                            lightmap_atlases=12, atlas_cell=40,
                            submission="corridor near to far; floor, ceiling, left, right")


def sprites(scene, count, size, atlas_size):
    rng = scene.rng
    background = scene.texture(1024, 512, 4, minimum="NEAREST", maximum="NEAREST",
                               mip=False)
    atlas = scene.texture(atlas_size, atlas_size, 4, minimum="NEAREST", maximum="NEAREST",
                          mip=False)
    scene.rect(0, 0, scene.width, scene.height, background)
    for _ in range(count):
        cell = rng.randrange(256)
        scene.rect(rng.randrange(scene.width-size+1), rng.randrange(scene.height-size+1),
                   size, size, atlas, (cell % 16)*size, (cell//16)*size)
    scene.parameters.update(sprites=count, sprite_size=size, atlas_size=atlas_size,
                            background=[1024, 512], placement="uniform fully on screen")


def make_scene(name, smoke=False):
    width, height = (1280, 720) if name in ("S2-720", "S5") else (640, 360)
    scene = Scene(name, width, height)
    if smoke:
        scene.width, scene.height = 64, 64
        sprites(scene, 8, 16, 256)
        return scene
    if name in ("S1", "S4"):
        s1(scene)
        if name == "S4":
            atlas = scene.texture(256, 256, 4, minimum="NEAREST", maximum="NEAREST",
                                  mip=False)
            for i in range(2000):
                size = scene.rng.randint(8, 32)
                cell = scene.rng.randrange(64)
                scene.rect(scene.rng.randrange(width-size+1), scene.rng.randrange(height-size+1),
                           size, size, atlas, (cell % 8)*32, (cell//8)*32, bool(i % 2))
            scene.parameters.update(hud_particles=2000, hud_size=[8, 32],
                                    hud_filter="alternating NEAREST/LINEAR; 1:1")
    elif name.startswith("S2"):
        s2(scene)
    elif name == "S3":
        sprites(scene, 16000, 16, 256)
    elif name == "S3b":
        sprites(scene, 40000, 8, 128)
    else:
        # Top 30% is an untextured fill; images and glyphs occupy the lower region.
        rng = scene.rng
        top = height*3//10
        for _ in range(20):
            w, h = rng.randint(64, 400), rng.randint(64, 400)
            tex = scene.texture(w, h, 4, minimum="NEAREST", maximum="NEAREST",
                                linear=True, mip=False)
            scene.rect(rng.randrange(width-w+1), rng.randrange(top, height-h+1), w, h, tex)
        atlas = scene.texture(256, 128, 1, minimum="NEAREST", maximum="NEAREST",
                              linear=True, mip=False)
        for _ in range(3000):
            cell = rng.randrange(256)
            scene.rect(rng.randrange(width-7), rng.randrange(top, height-15), 8, 16,
                       atlas, (cell % 32)*8, (cell//32)*16)
        scene.parameters.update(untextured_area_fraction=0.3, images=20, image_size=[64, 400],
                                glyphs=3000, glyph_size=[8, 16], glyph_atlas=[256, 128],
                                pitch="tightly packed", placement="below top 30% fill")
    return scene


class Trace:
    def __init__(self):
        self.tiles = []
        self.passes = 0
        self.pixels = 0
        self.unit_samples = [0, 0]

    def emit(self, target, taps):
        self.passes += 1
        target.extend(taps)


def rectangle(trace, target, primitive, bounds):
    _, bbox, tex, sx, sy, filtering = primitive
    x0, y0, x1, y1 = bounds
    tw, th = tex.width, tex.height
    for qy in range(y0 & ~1, y1, 2):
        for qx in range(x0 & ~1, x1, 2):
            for y in range(max(y0, qy), min(y1, qy+2)):
                coords = [(x, y) for x in range(max(x0, qx), min(x1, qx+2))]
                trace.pixels += len(coords)
                trace.unit_samples[0] += len(coords)
                passes = [tex.taps((sx+x-bbox[0]+0.5)/tw, (sy+y-bbox[1]+0.5)/th,
                                   0, filtering, 0) for x, y in coords]
                if filtering:
                    for taps in passes:
                        trace.emit(target, taps)
                else:
                    # 1:1 adjacent rectangle lanes cannot conflict in the RTL data banks.
                    trace.emit(target, tuple(dict.fromkeys(t for taps in passes for t in taps)))


def triangle(trace, target, primitive, bounds):
    _, _, bindings, verts = primitive
    a, b, c = verts
    area = (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])
    if area == 0:
        return
    if area < 0:
        b, c, area = c, b, -area
    edges = ((a, b), (b, c), (c, a))
    edge_coeff = [(p[1]-q[1], q[0]-p[0], p[0]*q[1]-p[1]*q[0],
                   q[1] < p[1] or (q[1] == p[1] and q[0] > p[0])) for p, q in edges]
    # Screen-space planes for reciprocal depth and attribute/depth.
    def plane(values):
        dx = ((values[1]-values[0])*(c[1]-a[1])
              - (values[2]-values[0])*(b[1]-a[1])) / area
        dy = ((b[0]-a[0])*(values[2]-values[0])
              - (c[0]-a[0])*(values[1]-values[0])) / area
        return dx, dy, values[0]-dx*a[0]-dy*a[1]
    vertices = (a, b, c)
    reciprocal = plane([v[2] for v in vertices])
    planes = [(plane([v[3][unit][0]*v[2] for v in vertices]),
               plane([v[3][unit][1]*v[2] for v in vertices]))
              for unit in range(len(bindings))]

    def at(x, y):
        z = reciprocal[0]*x + reciprocal[1]*y + reciprocal[2]
        return tuple(((u[0]*x+u[1]*y+u[2])/z, (v[0]*x+v[1]*y+v[2])/z)
                     for u, v in planes)

    x0, y0, x1, y1 = bounds
    for qy in range(y0 & ~1, y1, 2):
        for qx in range(x0 & ~1, x1, 2):
            covered = []
            for y in range(max(y0, qy), min(y1, qy+2)):
                for x in range(max(x0, qx), min(x1, qx+2)):
                    px, py = x+0.5, y+0.5
                    values = [(dx*px + dy*py + k, inclusive)
                              for dx, dy, k, inclusive in edge_coeff]
                    if all(value > 0 or (value == 0 and inclusive) for value, inclusive in values):
                        covered.append((px, py))
            if not covered:
                continue
            origin, right, down = at(qx+0.5, qy+0.5), at(qx+1.5, qy+0.5), at(qx+0.5, qy+1.5)
            selections = []
            for unit, tex in enumerate(bindings):
                u, v = origin[unit]
                rho = max(abs(right[unit][0]-u)*tex.width, abs(right[unit][1]-v)*tex.height,
                          abs(down[unit][0]-u)*tex.width, abs(down[unit][1]-v)*tex.height)
                selections.append(tex.select(math.log2(rho) if rho else -math.inf))
            trace.pixels += len(covered)
            for px, py in covered:
                coordinates = at(px, py)
                for unit, tex in enumerate(bindings):
                    trace.unit_samples[unit] += 1
                    for level, filtering in selections[unit]:
                        trace.emit(target, tex.taps(*coordinates[unit], level, filtering, unit))


def generate(scene):
    trace = Trace()
    # Build tile primitive lists in submission order, without changing the primitive order.
    nx, ny = (scene.width+63)//64, (scene.height+63)//64
    bins = [[] for _ in range(nx*ny)]
    for primitive in scene.primitives:
        x0, y0, x1, y1 = primitive[1]
        for ty in range(max(0, y0)//64, (min(scene.height, y1)+63)//64):
            for tx in range(max(0, x0)//64, (min(scene.width, x1)+63)//64):
                bins[ty*nx+tx].append(primitive)
    for ty in range(ny):
        for tx in range(nx):
            target = array("Q")
            for primitive in bins[ty*nx+tx]:
                x0, y0, x1, y1 = primitive[1]
                bounds = (max(x0, tx*64), max(y0, ty*64),
                          min(x1, (tx+1)*64, scene.width), min(y1, (ty+1)*64, scene.height))
                if bounds[0] < bounds[2] and bounds[1] < bounds[3]:
                    (rectangle if primitive[0] == "rect" else triangle)(
                        trace, target, primitive, bounds)
            trace.tiles.append(target)
    return trace


def traffic(tags):
    return sum(32 if tag & (1 << 29) else 64 for tag in tags)


def replay(trace, sets, ways):
    first = [-1] * (4*sets)
    second = [-1] * (4*sets) if ways == 2 else []
    misses, byte_count = 0, 0
    mask = sets-1
    for tile in trace.tiles:
        for event in tile:
            tag = event & ((1 << 30)-1)
            index = ((event >> 39)*sets) + ((event >> 30) & mask)
            old = first[index]
            if old == tag:
                continue
            if ways == 2:
                alternate = second[index]
                second[index] = old
                first[index] = tag
                if alternate == tag:
                    continue
            else:
                first[index] = tag
            misses += 1
            byte_count += 32 if tag & (1 << 29) else 64
    pass_time = trace.passes / 150e6
    return dict(line_misses=misses, texture_bytes=byte_count,
                passes=trace.passes, pixels_sampled=trace.pixels,
                misses_per_100_passes=100*misses/trace.passes,
                pass_ms=pass_time*1000, ddr_1GBps_ms=byte_count/1e6,
                ddr_2GBps_ms=byte_count/2e6,
                ddr_exceeds_pass_1GBps=byte_count/1e9 > pass_time,
                ddr_exceeds_pass_2GBps=byte_count/2e9 > pass_time)


def run(name, smoke):
    started = time.monotonic()
    scene = make_scene(name, smoke)
    trace = generate(scene)
    frame = set()
    tile_bytes = 0
    tile_lines = 0
    for tile in trace.tiles:
        tags = set(event & ((1 << 30)-1) for event in tile)
        tile_bytes += traffic(tags)
        tile_lines += len(tags)
        frame.update(tags)
    result = dict(scene=name, seed=SEED, smoke=smoke, resolution=[scene.width, scene.height],
                  commit=subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip(),
                  python=platform.python_version(), parameters=scene.parameters,
                  primitives=len(scene.primitives), textures=len(scene.textures),
                  triangles=sum(p[0] == "tri" for p in scene.primitives),
                  pixels_sampled=trace.pixels, unit_samples=trace.unit_samples,
                  sampled_overdraw=trace.pixels/(scene.width*scene.height), passes=trace.passes,
                  trace_line_events=sum(map(len, trace.tiles)),
                  compulsory_tile_bytes=tile_bytes, compulsory_tile_lines=tile_lines,
                  compulsory_frame_bytes=traffic(frame), compulsory_frame_lines=len(frame),
                  configurations={})
    print("scene config passes pixels misses DDR_bytes miss/100 pass_ms DDR1_ms DDR2_ms bound1/2",
          flush=True)
    for label, sets, ways in CONFIGS:
        row = replay(trace, sets, ways)
        result["configurations"][label] = row
        marks = ("!" if row["ddr_exceeds_pass_1GBps"] else "-")
        marks += "/" + ("!" if row["ddr_exceeds_pass_2GBps"] else "-")
        print(f"{name} {label} {trace.passes} {trace.pixels} {row['line_misses']} "
              f"{row['texture_bytes']} {row['misses_per_100_passes']:.3f} "
              f"{row['pass_ms']:.3f} {row['ddr_1GBps_ms']:.3f} "
              f"{row['ddr_2GBps_ms']:.3f} {marks}", flush=True)
    result["elapsed_seconds"] = time.monotonic()-started
    output = Path("build/gpu2rw/texcache")
    output.mkdir(parents=True, exist_ok=True)
    (output / f"{'smoke' if smoke else name}.json").write_text(json.dumps(result, indent=2)+"\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scene", choices=SCENES)
    parser.add_argument("--smoke", action="store_true")
    args = parser.parse_args()
    for scene_name in (("S3",) if args.smoke else (args.scene,) if args.scene else SCENES):
        run(scene_name, args.smoke)
