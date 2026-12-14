"""The pattern bench (game/scripts/foundry/visuals/bench_art.gd), modelled in Blender.

Storyboard (approved by the user, 14.12.2026): a thick, glued-up hardwood top with chamfered edges, dings and a
worn work area; legs joined to aprons with through tenons and wooden pegs; a cast parallel vise with ribs, a
threaded spindle and a tommy bar that turns when it is used; an anglepoise lamp with springs, knurled thumb
screws and a spun shade with a rolled lip. Paper, pencils, the star pattern and the clutter stay in the game.

Sizes are those of bench_art.gd (TOP 0.94, SIZE 1.4 x 0.8, lamp base, elbow and head, PAPER_AT) and of
ModelBench's collider, so everything on the bench stays where it was. Objects:

  bench_top (hardwood)  bench_frame (legs, aprons, stretchers, shelf, tenons, pegs)
  vise_body (cast iron, fixed)  vise_jaw (moving jaw and slide, origin at rest)  vise_handle (spindle and
  tommy bar, origin on the spindle axis; turns about z)  vise_steel (jaw plates and bolts)
  lamp_enamel (foot and shade)  lamp_steel (arms, springs, joints)

    PYTHONPATH=<bpy env> python3 tools/blender/model_bench.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/model_bench.glb"

TOP = 0.94
SIZE = (1.4, 0.8)
TOP_T = 0.08
LEG = 0.09
LEG_X, LEG_Z = 0.6, 0.31
# Vise: centred on x, its fixed jaw just behind the front edge, the moving jaw out over it.
VISE_X = -0.5
VISE_Z = SIZE[1] / 2  # front edge of the top
JAW_W = 0.125
JAW_OPEN = 0.03
# Lamp, as in bench_art.gd.
LAMP_BASE = Vector((0.5, TOP, -0.27))
LAMP_ELBOW = Vector((0.38, TOP + 0.44, -0.2))
LAMP_HEAD = Vector((0.1, TOP + 0.44, -0.06))
PAPER_AT = Vector((-0.12, TOP + 0.002, 0.03))

random.seed(1912)
K.reset()


# ------------------------------------------------------------------ top

def top():
    """Seven glued strips, each its own board (its own scan), a 5 mm chamfer round the outside, the front edge
    dinged, the middle dished a little by years of planing and sanding."""
    part = K.Part()
    n = 7
    w = SIZE[1] / n
    for i in range(n):
        z = -SIZE[1] / 2 + w * (i + 0.5)
        strip = K.plank((SIZE[0], TOP_T, w - 0.0003), seed=i * 1.7, warp=0.0, rough=0.0002, cuts=36, ease=0.0008)
        for v in strip.verts:
            p = v.co
            wx, wz = p.x, z + p.z
            if p.y > TOP_T / 2 - 0.004:
                # Worn hollow where the work is done, and shallow dings.
                dish = 0.0006 * math.exp(-((wx + 0.1) ** 2 / 0.18 + wz ** 2 / 0.08))
                p.y -= dish + max(0.0, K.noise3((wx * 9, 0, wz * 9), 1.0, 3.0) - 0.45) * 0.0012
            # Chamfer the outer edges of the whole top (the strips are planed flush as one).
            edge = min(SIZE[0] / 2 - abs(wx), SIZE[1] / 2 - abs(wz))
            if edge < 0.006 and p.y > TOP_T / 2 - 0.006:
                p.y -= (0.006 - edge) * 0.8
            if abs(wz) > SIZE[1] / 2 - 0.004 and wz > 0:
                # The front edge takes the knocks.
                p.z += min(0.0, K.noise3((wx * 25, p.y * 40, 0), 1.0, 7.0)) * 0.0025
        part.add(strip, K.xform((0, TOP - TOP_T / 2, z)), seed=random.random(), axis=(1, 0, 0))
    return part.commit("bench_top", 35)


# ------------------------------------------------------------------ frame

def peg(part, at, axis):
    """Wooden peg through a joint: its end stands 3 mm proud of the leg (`at` is on the leg's face)."""
    pg = K.cylinder(0.0075, 0.0075, 0.012, 10)
    K.bevel(pg, 0.0015, 1)
    K.jitter(pg, 0.0005, 120, random.random() * 9)
    axis = Vector(axis)
    part.add(pg, K.xform(Vector(at) - axis * 0.003, K.basis_y(axis)), seed=random.random(), axis=tuple(axis))


def frame():
    part = K.Part()
    leg_h = TOP - TOP_T
    for sx in (-1, 1):
        for sz in (-1, 1):
            leg = K.plank((leg_h, LEG, LEG), seed=sx * 3 + sz, warp=0.0006, rough=0.0002, cuts=6, ease=0.006)
            part.add(leg, K.xform((sx * LEG_X, leg_h / 2, sz * LEG_Z), K.rot_z(math.pi / 2)), seed=random.random())
    apron_y = TOP - 0.13
    for sz in (-1, 1):
        # Long apron: its tenons go right through the legs and stand 6 mm proud, a wedge in each.
        ap = K.plank((2 * LEG_X + LEG + 0.012, 0.1, 0.03), seed=sz * 5.0, warp=0.0015, cuts=24)
        part.add(ap, K.xform((0, apron_y, sz * (LEG_Z + 0.0155))), seed=random.random(), axis=(1, 0, 0))
        st = K.plank((2 * LEG_X + LEG + 0.012, 0.06, 0.05), seed=sz * 7.0, warp=0.0015, cuts=24)
        part.add(st, K.xform((0, 0.17, sz * LEG_Z)), seed=random.random(), axis=(1, 0, 0))
        for sx in (-1, 1):
            for y, h in ((apron_y, 0.1), (0.17, 0.06)):
                wedge = K.box((0.004, h * 0.8, 0.003))
                part.add(wedge, K.xform((sx * (LEG_X + LEG / 2 + 0.0062), y, sz * (LEG_Z + (0.0155 if h > 0.08 else 0)))),
                    seed=random.random(), axis=(0, 1, 0))
                peg(part, (sx * LEG_X, y + h * 0.18, sz * (LEG_Z + LEG / 2)), (0, 0, sz))
    for sx in (-1, 1):
        # End aprons and stretchers run into the legs from the side (blind tenons, pegged).
        ea = K.plank((2 * LEG_Z - LEG, 0.1, 0.03), seed=sx * 11.0, warp=0.001, cuts=12)
        part.add(ea, K.xform((sx * (LEG_X + 0.024), apron_y, 0), K.rot_y(math.pi / 2)), seed=random.random(), axis=(0, 0, 1))
        es = K.plank((2 * LEG_Z - LEG, 0.06, 0.05), seed=sx * 13.0, warp=0.001, cuts=12)
        part.add(es, K.xform((sx * LEG_X, 0.17, 0), K.rot_y(math.pi / 2)), seed=random.random(), axis=(0, 0, 1))
        for sz in (-1, 1):
            # (Clear of the long stretcher's tenon end, which comes out of this face at z 0.285..0.335.)
            for y, dz in ((apron_y - 0.02, 0.018), (0.17, 0.035)):
                peg(part, (sx * (LEG_X + LEG / 2), y, sz * (LEG_Z - dz)), (sx, 0, 0))
    # Slatted shelf: boards laid across the two long stretchers (top at 0.2), a little uneven.
    for i in range(10):
        x = -0.495 + i * 0.11 + random.uniform(-0.003, 0.003)
        sl = K.plank((2 * LEG_Z + 0.05, 0.022, 0.1), seed=20 + i, warp=0.0012, rough=0.0007, split_ends=0.002)
        part.add(sl, K.xform((x, 0.211, random.uniform(-0.006, 0.006)), K.rot_y(math.pi / 2 + math.radians(random.uniform(-0.8, 0.8)))),
            seed=random.random(), axis=(0, 0, 1))
    return part.commit("bench_frame", 35)


# ------------------------------------------------------------------ vise

def gusset(part, at, depth, height, toward, thick=0.012):
    """Triangular cast rib: a web from a tower down to the base, leaning `toward` (+1 / -1 along z)."""
    outline = [(0.0, 0.0), (toward * depth, 0.0), (0.0, height)]
    rib = K.prism(outline, thick)
    K.bevel(rib, 0.003, 2, 40)
    # prism: outline in (x, y), depth along z; turn so its x runs along z.
    part.add(rib, K.xform(at, K.rot_y(-math.pi / 2)), seed=0.3)


def vise():
    body = K.Part()
    steel = K.Part()
    x, z0 = VISE_X, VISE_Z
    y0 = TOP
    # Base plate bolted to the top, cast with a raised rim.
    base = K.box((0.15, 0.014, 0.16))
    K.bevel(base, 0.004, 2)
    body.add(base, K.xform((x, y0 + 0.007, z0 - 0.06)), seed=0.1)
    for bx in (-0.058, 0.058):
        for bz in (-0.12, -0.025):
            bolt = K.cylinder(0.011, 0.011, 0.008, 6)
            K.bevel(bolt, 0.0015, 1)
            steel.add(bolt, K.xform((x + bx, y0 + 0.018, z0 + bz)), seed=0.5)
    # Housing of the slide: a box section running from the fixed jaw to the front edge.
    housing = K.box((0.07, 0.05, 0.17))
    K.bevel(housing, 0.006, 2)
    body.add(housing, K.xform((x, y0 + 0.039, z0 - 0.04)), seed=0.2)
    # Fixed jaw tower at the back, with an anvil face behind it and ribs down to the base.
    tower = K.box((JAW_W + 0.01, 0.11, 0.05))
    K.bevel(tower, 0.006, 2)
    body.add(tower, K.xform((x, y0 + 0.085, z0 - 0.07)), seed=0.25)
    anvil = K.box((0.07, 0.022, 0.06))
    K.bevel(anvil, 0.004, 2)
    body.add(anvil, K.xform((x, y0 + 0.129, z0 - 0.125)), seed=0.3)
    for sx in (-1, 1):
        gusset(body, (x + sx * 0.03, y0 + 0.014, z0 - 0.095), 0.042, 0.1, -1)
    fixed_plate = K.box((JAW_W, 0.032, 0.008))
    K.bevel(fixed_plate, 0.0012, 1)
    steel.add(fixed_plate, K.xform((x, y0 + 0.124, z0 - 0.041)), seed=0.6)
    for sx in (-0.04, 0.04):
        screw = K.cylinder(0.005, 0.005, 0.002, 8)
        steel.add(screw, K.xform((x + sx, y0 + 0.124, z0 - 0.0365), K.rot_x(math.pi / 2)), seed=0.6)
    body.commit("vise_body", 40)
    steel.commit("vise_steel", 40)

    # Moving jaw: tower over the front edge on a slide bar that runs back into the housing.
    jaw = K.Part()
    jz = z0 - 0.041 + JAW_OPEN + 0.008  # face of the moving jaw plate
    jt = K.box((JAW_W + 0.01, 0.11, 0.05))
    K.bevel(jt, 0.006, 2)
    jaw.add(jt, K.xform((x, y0 + 0.085, jz + 0.033)), seed=0.35)
    slide = K.box((0.05, 0.034, 0.2))
    K.bevel(slide, 0.004, 2)
    jaw.add(slide, K.xform((x, y0 + 0.041, jz - 0.06)), seed=0.4)
    boss = K.cylinder(0.024, 0.026, 0.03, 20)
    K.bevel(boss, 0.003, 2)
    jaw.add(boss, K.xform((x, y0 + 0.041, jz + 0.07), K.rot_x(math.pi / 2)), seed=0.45)
    mplate = K.box((JAW_W, 0.032, 0.008))
    K.bevel(mplate, 0.0012, 1)
    jaw.add(mplate, K.xform((x, y0 + 0.124, jz + 0.004)), seed=0.6)
    jaw.commit("vise_jaw", 40, origin=(x, y0, jz))

    # Spindle (cut thread, visible where it leaves the boss) and the tommy bar with its two balls.
    h = K.Part()
    axis_y = y0 + 0.041
    hz = jz + 0.125
    thread = []
    for k in range(121):
        t = k / 120
        a = t * 2 * math.pi * 8
        thread.append(Vector((x + math.cos(a) * 0.0105, axis_y + math.sin(a) * 0.0105, hz - 0.015 - t * 0.045)))
    h.add(K.cylinder(0.0095, 0.0095, 0.06, 14), K.xform((x, axis_y, hz - 0.04), K.rot_x(math.pi / 2)), seed=0.7)
    h.add(K.tube(thread, 0.0016, 5), seed=0.7)
    collar = K.cylinder(0.017, 0.017, 0.03, 16)
    K.bevel(collar, 0.003, 2)
    h.add(collar, K.xform((x, axis_y, hz), K.rot_x(math.pi / 2)), seed=0.72)
    bar = K.cylinder(0.0065, 0.0065, 0.24, 10)
    h.add(bar, K.xform((x, axis_y, hz)), seed=0.74)
    for sy in (-1, 1):
        ball = K.sphere(0.0125, 14, 7)
        h.add(ball, K.xform((x, axis_y + sy * 0.12, hz)), seed=0.76)
    h.commit("vise_handle", 40, origin=(x, axis_y, hz))


# ------------------------------------------------------------------ lamp

def knurled_knob(r, h):
    """Knurled thumb screw head: a short cylinder whose rim is cut into fine ridges."""
    n = 24
    outline = []
    for k in range(n * 2):
        a = math.pi * k / n
        rr = r if k % 2 == 0 else r * 0.9
        outline.append((math.cos(a) * rr, math.sin(a) * rr))
    knob = K.prism(outline, h)
    K.bevel(knob, h * 0.15, 1, 60)
    return knob


def spring(part, a, b, offset, turns, radius=0.0065, wire=0.0014):
    along = b - a
    u = along.normalized().cross(Vector((0, 0, 1))).normalized()
    v = along.normalized().cross(u)
    pts = []
    for i in range(turns * 10 + 1):
        t = i / (turns * 10)
        ang = t * 2 * math.pi * turns
        pts.append(a + along * t + (u * math.cos(ang) + v * math.sin(ang)) * radius + u * offset)
    # Each end runs straight in to a cross pin between the two flat bars of the arm.
    part.add(K.tube([a + u * offset] + pts + [b + u * offset], wire, 5, caps=False), seed=0.3)
    for end in (a, b):
        pin = K.cylinder(0.0022, 0.0022, 0.03, 8)
        part.add(pin, K.xform(end + u * offset, K.rot_x(math.pi / 2)), seed=0.3)


def lamp():
    enamel = K.Part()
    steel = K.Part()
    base = LAMP_BASE
    # Cast foot: a heavy stepped disc with a boss for the column.
    foot = K.lathe([(0.0, 0.0), (0.075, 0.0), (0.077, 0.004), (0.074, 0.012), (0.066, 0.02), (0.04, 0.026),
        (0.026, 0.03), (0.024, 0.06), (0.019, 0.066), (0.0, 0.066)], 40, closed=False)
    enamel.add(foot, K.xform(base), seed=0.2)
    pivot = base + Vector((0, 0.075, 0))
    head = LAMP_HEAD
    elbow = LAMP_ELBOW
    target = PAPER_AT + Vector((0.02, 0, 0.02))
    d = (target - head).normalized()
    # The head joint sits behind the shade's cap, outside the shade and clear of the bulb.
    joint_h = head - d * 0.15
    # Yoke on the column and the two parallel arms (flat bar, as on real anglepoises).
    yoke = K.box((0.03, 0.02, 0.04))
    K.bevel(yoke, 0.004, 2)
    steel.add(yoke, K.xform(pivot - Vector((0, 0.005, 0))), seed=0.4)
    for side in (-0.012, 0.012):
        off = Vector((0, 0, side))
        for a, b in ((pivot, elbow), (elbow, joint_h)):
            seg = b - a
            arm = K.box((0.004, seg.length, 0.009))
            K.bevel(arm, 0.0012, 1)
            steel.add(arm, K.xform((a + b) / 2 + off, K.basis_y(seg)), seed=0.45)
    for joint in (pivot, elbow, joint_h):
        pin = K.cylinder(0.006, 0.006, 0.036, 10)
        steel.add(pin, K.xform(joint, K.rot_x(math.pi / 2)), seed=0.5)
        for side in (-1, 1):
            knob = knurled_knob(0.011, 0.007)
            steel.add(knob, K.xform(joint + Vector((0, 0, side * 0.0215))), seed=0.55)
    # The springs run between the two flat bars of each arm.
    spring(steel, pivot + (elbow - pivot) * 0.2, pivot + (elbow - pivot) * 0.75, 0.0, 14)
    spring(steel, elbow + (joint_h - elbow) * 0.15, elbow + (joint_h - elbow) * 0.6, 0.0, 10, 0.005)
    # A short stem from the top of the shade's cap up to the head joint.
    steel.add(K.tube([head - d * 0.115, joint_h], 0.006, 10), seed=0.5)
    # Spun shade with a rolled lip, a cap with the switch knob on top.
    shade_prof = [(0.078, 0.0), (0.073, 0.03), (0.042, 0.08), (0.024, 0.11), (0.0, 0.116), (0.0, 0.106),
        (0.019, 0.1), (0.037, 0.076), (0.068, 0.028), (0.073, 0.0), (0.078, -0.001)]
    m = K.xform(head + d * 0.02, K.basis_y(-d))
    enamel.add(K.lathe(shade_prof, 40), m, seed=0.6)
    enamel.add(K.torus(0.079, 0.0028, 40, 6), m, seed=0.6)
    cap = K.cylinder(0.02, 0.022, 0.03, 16)
    K.bevel(cap, 0.003, 2)
    enamel.add(cap, m @ K.xform((0, 0.125, 0)), seed=0.65)
    switch = K.cylinder(0.005, 0.005, 0.016, 8)
    steel.add(switch, m @ K.xform((0.022, 0.125, 0), K.rot_z(math.pi / 2)), seed=0.7)
    enamel.commit("lamp_enamel", 40)
    steel.commit("lamp_steel", 40)


top()
frame()
vise()
lamp()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/model_bench.py)")
print("wrote", OUT)
