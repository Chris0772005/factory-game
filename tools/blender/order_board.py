"""The order board (game/scripts/progression/order_board.gd), modelled in Blender.

Storyboard (approved by the user, 14.12.2026): a cork board in a moulded wooden frame, hung from a hook on a
cord; the order cards hang on push pins, have dog-ears and curl a little, and stir in the air. Text, header
and paper colour stay in the game.

Sizes are those of order_board.gd (cork 1.5 x 0.95 at y 1.55, three cards 0.42 x 0.62 lying on the cork with their
writing at z 0.0345, pins 0.24 above the card centres). The board faces +z with its back on the wall (z 0). Objects:

  board_cork  board_frame (moulding, cord)  board_hook  card_0 .. card_2 (each with its origin at its pin,
  so it can sway about it)  pins (heads and needles)

    PYTHONPATH=<bpy env> python3 tools/blender/order_board.py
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
OUT = ROOT / "game/assets/models/machinery/order_board.glb"

W, H = 1.5, 0.95
Y = 1.55
SLOTS = 3
TILTS = (-0.05, 0.03, -0.02)
CARD = (0.42, 0.62)
CARD_Z = 0.0315  # front of the paper, lying on the cork; the text lies 3 mm in front of it

random.seed(1977)
K.reset()


def cork():
    """Cork sheet on a backing board: crumbly cut edges, the surface pitted by old pins."""
    bm = K.box((W, H, 0.03))
    for k in range(1, 30):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(-W / 2 + W * k / 30, 0, 0), plane_no=(1, 0, 0))
    for k in range(1, 19):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, -H / 2 + H * k / 19, 0), plane_no=(0, 1, 0))
    for v in bm.verts:
        p = v.co
        if p.z > 0:
            p.z += K.noise3(p * 13, 1.0, 1.0) * 0.0012 - 0.0008
    part = K.Part()
    part.add(bm, K.xform((0, Y, 0.015)), seed=0.3)
    return part.commit("board_cork", 50)


def frame():
    """Moulded frame: a rounded front profile, mitred corners, a cord from two screw eyes to the hook."""
    part = K.Part()
    prof_w, prof_t = 0.06, 0.05
    outline = [(-prof_w / 2, 0.0), (prof_w / 2, 0.0), (prof_w / 2, prof_t * 0.7), (prof_w * 0.3, prof_t),
        (-prof_w * 0.1, prof_t), (-prof_w * 0.35, prof_t * 0.82), (-prof_w / 2, prof_t * 0.55)]
    sides = (
        (Vector((0, Y + H / 2 + prof_w / 2 - 0.01, 0)), Vector((1, 0, 0)), W + 2 * prof_w - 0.02),
        (Vector((0, Y - H / 2 - prof_w / 2 + 0.01, 0)), Vector((-1, 0, 0)), W + 2 * prof_w - 0.02),
        (Vector((W / 2 + prof_w / 2 - 0.01, Y, 0)), Vector((0, -1, 0)), H + 2 * prof_w - 0.02),
        (Vector((-W / 2 - prof_w / 2 + 0.01, Y, 0)), Vector((0, 1, 0)), H + 2 * prof_w - 0.02))
    for centre, run, length in sides:
        # Build along X with the profile in (y=outward, z=depth), then mitre both ends at 45 degrees.
        bm = bmesh.new()
        n = 24
        rows = []
        for k in range(n + 1):
            x = -length / 2 + length * k / n
            row = []
            for oy, oz in outline:
                # Mitre: the inner side (oy < 0) is shorter by twice its distance in from the outer edge.
                cut = (prof_w / 2 + oy)
                xx = max(-length / 2 + cut, min(length / 2 - cut, x)) if k in (0, n) else x
                row.append(bm.verts.new((xx, -oy, oz)))
            rows.append(row)
        m = len(outline)
        for a, b in zip(rows, rows[1:]):
            for i in range(m):
                j = (i + 1) % m
                bm.faces.new((a[i], a[j], b[j], b[i]))
        bm.faces.new(rows[0][::-1])
        bm.faces.new(rows[-1])
        K.jitter(bm, 0.0004, 50, random.random() * 9)
        ang = math.atan2(run.y, run.x)
        part.add(bm, K.xform(centre, K.rot_z(ang)), seed=random.random(), axis=(1, 0, 0))
    # Picture cord: from two eyes on the top rail up to the hook and back, sagging a little.
    hook = Vector((0, Y + H / 2 + 0.28, 0.012))
    for sx in (-1, 1):
        eye = Vector((sx * 0.45, Y + H / 2 + 0.05, 0.012))
        path = [eye.lerp(hook, t) + Vector((0, -math.sin(math.pi * t) * 0.012, 0)) for t in [k / 12 for k in range(13)]]
        part.add(K.tube(path, 0.0025, 6), seed=0.9, axis=tuple((hook - eye).normalized()))
        part.add(K.torus(0.008, 0.0018, 12, 5), K.xform(eye, K.rot_x(math.pi / 2) @ K.rot_z(math.pi / 2)), seed=0.9)
    part.commit("board_frame", 40)
    # A forged wall hook the cord hangs from.
    h = K.Part()
    plate = K.box((0.03, 0.05, 0.004))
    K.bevel(plate, 0.0012, 1)
    h.add(plate, K.xform((0, hook.y + 0.012, 0.002)), seed=0.2)
    curl = K.arc_points((0, hook.y + 0.006, 0.02), (0, 1, 0), (0, 0, 1), 0.014, -math.pi, 0.2, 10)
    h.add(K.tube([Vector((0, hook.y + 0.02, 0.004))] + curl, 0.003, 6), seed=0.2)
    h.commit("board_hook", 40)


def card(i):
    """A card hanging from its pin: paper 0.5 mm thick, the lower edge curling out, one lower corner
    dog-eared (folded forward), built with its origin at the pin."""
    w, hgt = CARD
    nx, ny = 14, 20
    bm = bmesh.new()
    grid = []
    for j in range(ny + 1):
        row = []
        for k in range(nx + 1):
            x = -w / 2 + w * k / nx
            y = -hgt / 2 + hgt * j / ny
            row.append(Vector((x, y, 0.0)))
        grid.append(row)
    fold_side = 1 if i % 2 == 0 else -1
    ear = 0.035 + 0.01 * i
    for j in range(ny + 1):
        for k in range(nx + 1):
            p = grid[j][k]
            below = max(0.0, (-hgt / 2 + 0.09) - p.y) / 0.09  # 0 above the curl, 1 at the lower edge
            p.z += 0.003 * below * below
            # Dog-ear: a corner folded forward about the diagonal at `ear` from the corner.
            cx, cy = fold_side * w / 2, -hgt / 2
            dist = (fold_side * (p.x - cx) * -1 + (p.y - cy))
            if dist < ear * 0.7:
                lift = (ear * 0.7 - dist)
                p.z += lift * 0.55
                p.x -= fold_side * lift * 0.25
                p.y += lift * 0.25
            p.z += K.noise3((p.x * 4, p.y * 4, i), 1.0, i) * 0.0008
    verts = [[bm.verts.new(p) for p in row] for row in grid]
    back = [[bm.verts.new(p - Vector((0, 0, 0.0005))) for p in row] for row in grid]
    for j in range(ny):
        for k in range(nx):
            bm.faces.new((verts[j][k], verts[j][k + 1], verts[j + 1][k + 1], verts[j + 1][k]))
            bm.faces.new((back[j][k], back[j + 1][k], back[j + 1][k + 1], back[j][k + 1]))
    x = -W / 2 + W * (i + 0.5) / SLOTS
    pin = Vector((x, Y + 0.24, CARD_Z))
    centre = Vector((x, Y - 0.03, CARD_Z))
    rot = K.rot_z(TILTS[i])
    part = K.Part()
    part.add(bm, K.xform(centre, rot), seed=0.1 * i)
    return part.commit("card_%d" % i, 50, origin=tuple(pin), recalc=False)


def pins():
    part = K.Part()
    for i in range(SLOTS):
        x = -W / 2 + W * (i + 0.5) / SLOTS
        at = Vector((x, Y + 0.24, CARD_Z))
        head = K.lathe([(0.0, 0.0), (0.006, 0.0), (0.0065, 0.002), (0.004, 0.004), (0.0035, 0.012), (0.0075, 0.015),
            (0.008, 0.019), (0.0, 0.02)], 16, closed=False)
        tilt = K.rot_x(math.radians(random.uniform(-6, 6))) @ K.rot_y(math.radians(random.uniform(-6, 6)))
        part.add(head, K.xform(at, tilt @ K.rot_x(math.pi / 2)), seed=0.5)
        needle = K.cylinder(0.0007, 0.0007, 0.016, 6)
        part.add(needle, K.xform(at - Vector((0, 0, 0.008)), K.rot_x(math.pi / 2)), seed=0.5)
    return part.commit("pins", 40)


cork()
frame()
for i in range(SLOTS):
    card(i)
pins()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/order_board.py)")
print("wrote", OUT)
