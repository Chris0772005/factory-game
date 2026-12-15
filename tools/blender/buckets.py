"""The scrap bucket and the water bucket (game/scripts/foundry/stations/scrap_bucket.gd, water_bucket.gd),
modelled in Blender: one build, two sizes, two files.

Storyboard (approved by the user, 15.12.2026): galvanised buckets with a rolled rim, two pressed beads and a
folded bottom seam, dents and scratches (the scrap bucket more than the water bucket), riveted ears and a
wire bail with a wooden grip that tips over when the bucket is put down; the water bucket cleaner, with a
lime ring inside at the water line. (Blacksmith Master's buckets and tubs as the comparison.)

Sizes are those of the stations (scrap: radius 0.24, height 0.36; water: radius 0.17, height 0.3). Objects
in each file:

  bucket_shell (sheet with wall thickness, beads, rolled rim, bottom seam; ears and rivets)
  bucket_bail (wire, origin on the ears' pivot, turns about x)  bucket_grip (wooden grip, same origin)
  bucket_lime (water bucket only: the scale ring inside)

    PYTHONPATH=<bpy env> python3 tools/blender/buckets.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery"
SHEET = 0.0008


def build(radius, height, dents, seed, lime_y=None):
    random.seed(seed)
    K.reset()
    rb = radius - 0.035 * radius / 0.24  # radius at the floor (the bucket tapers)
    ear_y = height - 0.035

    def wall_r(y):
        return rb + (radius - rb) * (y / height)

    beads = (height * 0.3, height * 0.68)

    def bead(y):
        # Two beads pressed outward round the wall, 2.5 mm proud, 14 mm wide.
        return sum(0.0025 * math.exp(-((y - b) / 0.006) ** 2) for b in beads)

    # Outer skin up from the bottom seam, the rolled rim, the inner skin back down, the floor.
    outer, inner = [], []
    n = 32
    for i in range(n + 1):
        y = 0.012 + (height - 0.018) * i / n
        r = wall_r(y) + bead(y)
        outer.append((r, y))
        inner.append((r - SHEET, y))
    prof = [(0.0, 0.004), (rb - 0.012, 0.004), (rb - 0.006, 0.0), (rb + 0.003, 0.0), (rb + 0.004, 0.008),
        (wall_r(0.012) + 0.0015, 0.012)]
    prof += outer[1:]
    prof += inner[::-1][:-1]
    prof += [(wall_r(0.014) - SHEET, 0.014), (rb - 0.01, 0.0065), (0.0, 0.0065)]

    def dent(p, a, i):
        # A few broad dents (knocks) and fine noise; the rim and the floor stay round (they are stiff).
        y = p.y
        if 0.03 < y < height - 0.02:
            d = 0.0
            for k in range(3):
                ca = random_angles[k]
                cy = random_heights[k]
                da = math.atan2(math.sin(a - ca), math.cos(a - ca))
                d += dents * math.exp(-(da / 0.35) ** 2 - ((y - cy) / 0.05) ** 2)
            d += K.noise3((p.x * 25, y * 25, p.z * 25), 1.0, seed) * 0.0006 * (1 + dents * 400)
            s = 1.0 - d / max(math.hypot(p.x, p.z), 1e-6)
            p.x *= s
            p.z *= s
        return p

    random_angles = [random.uniform(0, 2 * math.pi) for _ in range(3)]
    random_heights = [random.uniform(0.08, height - 0.08) for _ in range(3)]
    shell = K.Part()
    shell.add(K.lathe(prof, 48, deform=dent, closed=False), seed=0.2)
    # The rolled rim: a wire inside the sheet's curl.
    rim = K.torus(radius + 0.0015, 0.0042, 64, 8)
    shell.add(rim, K.xform((0, height - 0.003, 0)), seed=0.25)
    # Ears: a pressed plate on each side, two rivets, a hole the bail hooks through.
    for sx in (-1, 1):
        r_ear = wall_r(ear_y) + 0.0008
        plate = K.box((0.004, 0.045, 0.032))
        K.bevel(plate, 0.0015, 1)
        shell.add(plate, K.xform((sx * (r_ear + 0.002), ear_y - 0.008, 0)), seed=0.3)
        # The pin the bail hooks over, riveted through the ear, with a domed head outside the hook.
        pin_out = radius + 0.012 + 0.0045
        pin = K.cylinder(0.0025, 0.0025, pin_out - r_ear, 8)
        shell.add(pin, K.xform((sx * (r_ear + pin_out) / 2, ear_y, 0), K.rot_z(math.pi / 2)), seed=0.3)
        head = K.sphere(0.0045, 10, 5)
        shell.add(head, K.xform((sx * pin_out, ear_y, 0), scale=(0.55, 1, 1)), seed=0.3)
        for dz in (-0.0095, 0.0095):
            rv = K.sphere(0.0028, 8, 4)
            shell.add(rv, K.xform((sx * (r_ear + 0.004), ear_y - 0.02, dz), scale=(0.6, 1, 1)), seed=0.3)
    shell.commit("bucket_shell", 35)

    # Bail: wire from ear to ear over the top, its ends bent into hooks through the ears. Built upright
    # about the pivot (the ears' axis at ear_y); the game tips it.
    pivot = Vector((0, ear_y, 0))
    # The bail clears the rolled rim; it is taller than the bucket is wide, so put down it falls to the side
    # and hangs against the wall (BAIL_REST in the game, worked out for these shapes).
    span = radius + 0.012
    rise = span * 1.12
    path = []
    steps = 24
    for i in range(steps + 1):
        t = i / steps
        a = math.pi * t
        path.append(Vector((-span * math.cos(a), ear_y + rise * math.sin(a) ** 0.8, 0)))
    bail = K.Part()
    bail.add(K.tube(path, 0.0032, 8), seed=0.4)
    for sx in (-1, 1):
        hook = K.torus(0.0055, 0.0028, 12, 6)
        bail.add(hook, K.xform((sx * span, ear_y, 0), K.rot_z(math.pi / 2)), seed=0.4)
    bail.commit("bucket_bail", 40, origin=tuple(pivot))
    # Wooden grip on the middle of the bail: a turned roll, a little worn.
    grip = K.Part()
    gl = min(0.11, radius * 0.5)
    roll = K.lathe([(0.0, -gl / 2), (0.009, -gl / 2), (0.0115, -gl / 2 + 0.006), (0.0125, 0.0), (0.0115, gl / 2 - 0.006),
        (0.009, gl / 2), (0.0, gl / 2)], 14, closed=False)
    K.jitter(roll, 0.0003, 60, seed)
    grip.add(roll, K.xform((0, ear_y + rise, 0), K.rot_z(math.pi / 2)), seed=0.45, axis=(0, 1, 0))
    grip.commit("bucket_grip", 40, origin=tuple(pivot))
    if lime_y is not None:
        # A ring of scale inside at the water line: rough, wider in places, faces turned inward.
        lime = K.Part()
        bm = K.lathe([(wall_r(lime_y + 0.012) - SHEET - 0.0004, lime_y + 0.012), (wall_r(lime_y) - SHEET - 0.0007, lime_y),
            (wall_r(lime_y - 0.03) - SHEET - 0.0004, lime_y - 0.03)], 48, closed=False)
        for v in bm.verts:
            v.co.y += K.noise3((v.co.x * 30, 0, v.co.z * 30), 1.0, seed) * 0.004
        lime.add(bm, seed=0.5)
        lime.commit("bucket_lime", 30, recalc=False)
    return K


for name, radius, height, dents, seed, lime in (("scrap_bucket", 0.24, 0.36, 0.006, 11, None),
        ("water_bucket", 0.17, 0.3, 0.002, 12, 0.3 - 0.07)):
    kit = build(radius, height, dents, seed, lime)
    kit.stats()
    kit.export_glb(OUT / (name + ".glb"), "Molten Mates, made in Blender (tools/blender/buckets.py)")
    print("wrote", name)
