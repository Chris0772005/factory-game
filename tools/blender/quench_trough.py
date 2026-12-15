"""The quench trough (game/scripts/foundry/stations/quench_trough.gd), modelled in Blender.

Storyboard (approved by the user, 14.12.2026): a galvanised sheet tub with a rolled rim, a bead pressed round
the walls and one in the floor, lapped corner seams and a bottom seam full of rivets; lime rings and a rust
line at the water level inside; two brick piers under it. Handles and the drain cock stay in the game
(MachineDetail), the water too (fx_water on the shape exported here).

Sizes are those of QuenchTrough (SIZE 1.5 x 0.62 x 0.72, walls leaning out by 0.06 rad about mid-height, floor
at 0.12, WATER_Y 0.5), so the colliders, the bucket reach and the handles stay right. Objects:

  trough_tub (galvanised sheet, rim, beads, seams, rivets)  trough_scale (lime and rust band at the water line)
  trough_water (flat surface at y 0; the game lifts it to WATER_Y)  trough_bricks (two piers)

    PYTHONPATH=<bpy env> python3 tools/blender/quench_trough.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
import bmesh  # noqa: E402  (after the kit: bpy provides it)
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/quench_trough.glb"

SIZE = (1.5, 0.62, 0.72)
FLOOR = 0.12
MID = FLOOR + (SIZE[1] - FLOOR) / 2
LEAN = math.tan(0.06)
WATER_Y = 0.5
SHEET = 0.0015
CORNER = 0.04
# Outer half sizes at the floor; every ring is this rectangle grown by d (and its corners with it).
HX0 = SIZE[0] / 2 - (MID - FLOOR) * LEAN
HZ0 = SIZE[2] / 2 - (MID - FLOOR) * LEAN
WALL_BEAD = 0.30

random.seed(1955)
K.reset()


def grow(y):
    """How far the outer wall stands out at height y beyond its floor outline (lean plus the wall bead)."""
    d = (y - FLOOR) * LEAN
    t = (y - WALL_BEAD) / 0.014
    if abs(t) < 1:
        d += 0.0045 * (0.5 + 0.5 * math.cos(math.pi * t))
    return d


def ring(d, y, steps=6):
    r = max(CORNER + d, 0.003)
    return K.round_rect(HX0 + d, HZ0 + d, r, y, steps)


def dense(pts, step=0.015):
    """The closed path with extra points so no stretch is longer than `step`."""
    out = []
    for a, b in zip(pts, pts[1:] + pts[:1]):
        a, b = Vector(a), Vector(b)
        n = max(1, int((b - a).length / step))
        out += [a.lerp(b, k / n) for k in range(n)]
    return out


def loft(profile, cap_first=True, cap_last=True, steps=6):
    """Skin through rounded-rectangle rings given as (d, y); optionally fill the first and last ring."""
    bm = bmesh.new()
    rows = []
    for d, y in profile:
        rows.append([bm.verts.new(p) for p in ring(d, y, steps)])
    n = len(rows[0])
    for a, b in zip(rows, rows[1:]):
        for k in range(n):
            j = (k + 1) % n
            bm.faces.new((a[k], a[j], b[j], b[k]))
    if cap_first:
        bm.faces.new(rows[0][::-1])
    if cap_last:
        bm.faces.new(rows[-1])
    return bm


def tub():
    part = K.Part()
    # Floor (outside, then the wall up to the rim), with a bead pressed up into the floor.
    outer = [(-0.3, FLOOR), (-0.2, FLOOR), (-0.135, FLOOR), (-0.125, FLOOR + 0.0045), (-0.115, FLOOR), (-0.03, FLOOR),
        (-0.008, FLOOR + 0.001), (0.0, FLOOR + 0.008)]
    y = FLOOR + 0.02
    while y < SIZE[1] - 0.004:
        outer.append((grow(y), y))
        y += 0.004 if abs(y - WALL_BEAD) < 0.02 else 0.03
    outer.append((grow(SIZE[1]), SIZE[1]))
    inner = [(d - SHEET, yy) for d, yy in reversed(outer[7:])]
    inner += [(-0.008 - SHEET, FLOOR + 0.0025), (-0.03, FLOOR + SHEET), (-0.115, FLOOR + SHEET),
        (-0.125, FLOOR + 0.0045 + SHEET), (-0.135, FLOOR + SHEET), (-0.2, FLOOR + SHEET), (-0.3, FLOOR + SHEET)]
    shell = loft(outer + [(grow(SIZE[1]) - SHEET * 0.5, SIZE[1] + 0.0008)] + inner)
    part.add(shell, seed=0.2)
    # Rolled rim over a wire, all the way round.
    top = grow(SIZE[1])
    path = ring(top + 0.0085, SIZE[1] - 0.006, 8)
    part.add(K.tube(path, 0.0105, 10, closed=True), seed=0.25)
    # Lapped corner seams: a strip on each long wall by the corner, six rivets down it.
    for sx in (-1, 1):
        for sz in (-1, 1):
            x = sx * (HX0 - CORNER - 0.018)
            pts, rivets = [], []
            for k in range(13):
                yy = FLOOR + 0.02 + (SIZE[1] - 0.05 - FLOOR) * k / 12
                pts.append((x, yy, sz * (HZ0 + grow(yy) + 0.0006)))
            for k in range(12):
                a, b = Vector(pts[k]), Vector(pts[k + 1])
                if min(a.y, b.y) < WALL_BEAD + 0.016 and max(a.y, b.y) > WALL_BEAD - 0.016:
                    continue  # the strip stops either side of the wall bead
                seg = K.box((0.028, (b - a).length + 0.0004, 0.0012))
                K.bevel(seg, 0.0004, 1, 60)
                part.add(seg, K.xform((a + b) / 2, K.rot_x(sz * 0.06)), seed=0.3)
            for k in range(6):
                yy = FLOOR + 0.06 + (SIZE[1] - 0.14 - FLOOR) * k / 5
                rivet(part, Vector((x, yy, sz * (HZ0 + grow(yy) + 0.0012))), Vector((0, -0.06, sz)))
    # Bottom seam: a row of rivets round the foot of the walls.
    for sz in (-1, 1):
        for k in range(19):
            x = -HX0 + CORNER + 0.03 + (2 * (HX0 - CORNER) - 0.06) * k / 18
            rivet(part, Vector((x, FLOOR + 0.025, sz * (HZ0 + grow(FLOOR + 0.025)))), Vector((0, -0.06, sz)))
    for sx in (-1, 1):
        for k in range(8):
            z = -HZ0 + CORNER + 0.03 + (2 * (HZ0 - CORNER) - 0.06) * k / 7
            rivet(part, Vector((sx * (HX0 + grow(FLOOR + 0.025)), FLOOR + 0.025, z)), Vector((sx, -0.06, 0)))
    return part.commit("trough_tub", 40)


def rivet(part, at, normal):
    head = K.lathe([(0.0, 0.0035), (0.0035, 0.0028), (0.0058, 0.0012), (0.0062, 0.0), (0.0, 0.0)], 10, closed=False)
    part.add(head, K.xform(at, K.basis_y(normal)), seed=0.35)


def scale_band():
    """Lime and rust where the water stands: a thin band just inside the wall with a ragged upper edge."""
    bm = bmesh.new()
    lo = [bm.verts.new(p) for p in dense(ring(grow(WATER_Y - 0.03) - SHEET - 0.0005, WATER_Y - 0.03, 10))]
    hi = []
    for p in dense(ring(grow(WATER_Y + 0.025) - SHEET - 0.0005, WATER_Y + 0.025, 10)):
        q = Vector(p)
        q.y += (K.noise3(q * 9, 1.0, 2.0) + 0.6 * K.noise3(q * 31, 1.0, 5.0)) * 0.012
        hi.append(bm.verts.new(q))
    n = len(lo)
    for k in range(n):
        j = (k + 1) % n
        # Wound so the band faces into the tub (it is open; recomputed normals would point at the wall).
        bm.faces.new((lo[k], hi[k], hi[j], lo[j]))
    part = K.Part()
    part.add(bm, seed=0.5)
    return part.commit("trough_scale", 60, recalc=False)


def water():
    d = grow(WATER_Y) - SHEET - 0.002
    bm = bmesh.new()
    rim = [bm.verts.new(p) for p in ring(d, 0.0, 10)]
    bm.faces.new(rim)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    part = K.Part()
    part.add(bm, seed=0.0)
    return part.commit("trough_water", 10, origin=(0, 0, 0))


def piers():
    part = K.Part()
    size = (0.24, 0.059, 0.115)
    for sx in (-1, 1):
        cx = sx * (SIZE[0] / 2 - 0.2)
        for course in range(2):
            y = size[1] / 2 + course * (size[1] + 0.002)
            for k in range(3):
                for col in (-1, 1):
                    # The upper course is shifted so its joints do not line up with the lower one's.
                    z = (k - 1) * (size[0] + 0.006) + (col * 0.03 if course else 0.0)
                    x = cx + col * (size[2] / 2 + 0.003)
                    rot = K.rot_y(math.pi / 2 + math.radians(random.uniform(-3, 3)))
                    part.add(K.brick(random.random() < 0.3, size), K.xform((x + random.uniform(-0.004, 0.004), y, z), rot),
                        axis=(0, 0, 1))
    return part.commit("trough_bricks", 40)


tub()
scale_band()
water()
piers()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/quench_trough.py)")
print("wrote", OUT)
