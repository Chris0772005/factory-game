"""The restoration bench in the scrap hall (game/scripts/foundry/stations/restore_bench.gd, stage U24), modelled
in Blender.

Storyboard (decided by Claude on the user's standing instruction of 15.12.2026; compared with Workshop
Simulator's cleaning, sanding and painting benches and with real restorers' benches): a steel-framed bench
with a thick laminated beech top and a steel angle along its front edge; in the middle a heavy turntable
(cast foot, bearing, steel plate with a rubber mat) on which the find turns while it is worked; at the left
a bench polisher (grey-green motor on a cast foot, a switch box, a cloth buffing wheel on each tapered
spindle, one stained with brown polishing compound); at the right the tools lying ready: a wire brush, a
planishing hammer, a steel dolly, a tin of polish and folded rags; behind, a low shelf with tins and jars
and an articulated lamp clamped to the back edge that hangs over the turntable.

Sizes are those of RestoreBench (SIZE 1.9 x 0.9 x 0.8, faces +Z, top at 0.9; TURN the middle of the
turntable's plate). Objects:

  rb_top (the beech top)  rb_frame (painted steel frame, shelf rails, angle, lamp clamp)  rb_shelf (plywood)
  rb_turn_base (cast foot of the turntable)  rb_turntable (plate, origin on its axis: it turns)  rb_mat
  rb_motor (painted motor, foot, switch box)  rb_steel (spindles, nuts, dolly, hammer head, brush back plate)
  rb_buff (cloth wheels)  rb_compound (the stained wheel's face)  rb_handles (wooden handles)
  rb_bristles (wire brush)  rb_tins (tins and jars)  rb_rags  rb_lamp (arm and shade)  rb_bulb

    PYTHONPATH=<bpy env> python3 tools/blender/restore_bench.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/restore_bench.glb"

SX, TOP, SZ = 1.9, 0.9, 0.8
TOP_T = 0.05
TUBE = 0.04
LEG_X, LEG_Z = SX / 2 - 0.06, SZ / 2 - 0.06
# The turntable: middle of the plate's top (RestoreBench.TURN), its radius and the foot under it.
TURN = Vector((0.05, TOP + 0.105, 0.06))
PLATE_R = 0.19
# The polisher's spindle axis (along x) and its middle.
POLISH = Vector((-0.6, TOP + 0.16, -0.12))
BUFF_R, BUFF_W = 0.075, 0.04
# Right end: where the tools lie.
TOOLS_X = 0.6

random.seed(24)
K.reset()


def top():
    part = K.Part()
    # Laminated beech: many narrow strips glued side by side along x.
    n = 16
    w = SZ / n
    for i in range(n):
        z = -SZ / 2 + w * (i + 0.5)
        p = K.plank((SX, TOP_T, w - 0.0006), seed=i * 1.7, warp=0.0003, rough=0.0002, cuts=30, ease=0.001)
        part.add(p, K.xform((0, TOP - TOP_T / 2, z)), seed=random.random(), axis=(1, 0, 0))
    # The low shelf at the back of the top (on two blocks), for the tins.
    shelf = K.plank((SX - 0.5, 0.02, 0.14), seed=4.2, warp=0.0008, rough=0.0003, cuts=24)
    part.add(shelf, K.xform((0.2, TOP + 0.13, -SZ / 2 + 0.08)), seed=0.31, axis=(1, 0, 0))
    for x in (-0.55, 0.2, 0.95 - 0.06):
        block = K.plank((0.06, 0.12, 0.12), seed=x, warp=0.0, rough=0.0003, cuts=2)
        part.add(block, K.xform((x if x < 0.9 else 0.86, TOP + 0.06, -SZ / 2 + 0.08)), seed=random.random(), axis=(0, 1, 0))
    part.commit("rb_top", 30)


def square_tube(a, b, s=TUBE):
    """A square steel tube from a to b (axis-aligned)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    size = [s, s, s]
    for i in range(3):
        if abs(d[i]) > 1e-6:
            size[i] = abs(d[i])
    bm = K.box(tuple(size))
    K.bevel(bm, 0.003, 1)
    return bm, K.xform(tuple((a + b) / 2))


def frame():
    part = K.Part()
    leg_top = TOP - TOP_T
    for sx in (-1, 1):
        for sz in (-1, 1):
            bm, m = square_tube((sx * LEG_X, 0.0, sz * LEG_Z), (sx * LEG_X, leg_top, sz * LEG_Z))
            part.add(bm, m, seed=random.random())
            # Levelling foot: a disc and its thread.
            foot = K.cylinder(0.03, 0.032, 0.012, 16)
            K.bevel(foot, 0.002, 1)
            part.add(foot, K.xform((sx * LEG_X, 0.006, sz * LEG_Z)), seed=random.random())
    for y in (leg_top - TUBE / 2, 0.16):
        for sz in (-1, 1):
            bm, m = square_tube((-LEG_X, y, sz * LEG_Z), (LEG_X, y, sz * LEG_Z))
            part.add(bm, m, seed=random.random(), axis=(1, 0, 0))
        for sx in (-1, 1):
            bm, m = square_tube((sx * LEG_X, y, -LEG_Z), (sx * LEG_X, y, LEG_Z))
            part.add(bm, m, seed=random.random(), axis=(0, 0, 1))
    # Steel angle along the front edge of the top: a vertical leg over the edge and a lip on the top.
    face = K.box((SX + 0.004, TOP_T + 0.006, 0.004))
    part.add(face, K.xform((0, TOP - TOP_T / 2 - 0.003, SZ / 2 + 0.002)), seed=0.12, axis=(1, 0, 0))
    lip = K.box((SX + 0.004, 0.004, 0.035))
    part.add(lip, K.xform((0, TOP + 0.002, SZ / 2 - 0.0155)), seed=0.13, axis=(1, 0, 0))
    # Countersunk screws along the lip.
    for k in range(9):
        x = -SX / 2 + 0.1 + k * (SX - 0.2) / 8
        part.add(K.cylinder(0.005, 0.005, 0.002, 10), K.xform((x, TOP + 0.0045, SZ / 2 - 0.016)), seed=0.14)
    # The lamp's clamp at the back edge, right of the middle.
    clamp = K.box((0.05, 0.11, 0.05))
    K.bevel(clamp, 0.004, 1)
    part.add(clamp, K.xform((0.42, TOP - 0.02, -SZ / 2 - 0.02)), seed=0.5)
    screw = K.cylinder(0.006, 0.006, 0.08, 10)
    part.add(screw, K.xform((0.42, TOP - 0.1, -SZ / 2 + 0.0)), seed=0.51)
    part.commit("rb_frame", 35)
    shelf = K.Part()
    ply = K.plank((2 * LEG_X - TUBE, 0.018, 2 * LEG_Z - TUBE), seed=2.0, warp=0.0, rough=0.0002, cuts=12)
    shelf.add(ply, K.xform((0, 0.16 + TUBE / 2 + 0.009, 0)), seed=0.6, axis=(1, 0, 0))
    shelf.commit("rb_shelf", 30)


def turntable():
    base = K.Part()
    prof = [(0.0, 0.0), (0.13, 0.0), (0.13, 0.012), (0.11, 0.02), (0.05, 0.05), (0.04, 0.075), (0.0, 0.075)]
    foot = K.lathe(prof, 40, closed=False)
    base.add(foot, K.xform((TURN.x, TOP, TURN.z)), seed=0.2)
    # Three bolts through the foot into the top.
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.3
        bolt = K.cylinder(0.009, 0.009, 0.008, 6)
        base.add(bolt, K.xform((TURN.x + math.sin(a) * 0.105, TOP + 0.015, TURN.z + math.cos(a) * 0.105)), seed=0.21)
    base.commit("rb_turn_base", 40)
    plate = K.Part()
    # The plate turns about its axis: built around the origin, placed by the commit's origin.
    prof = [(0.0, -0.03), (0.035, -0.03), (0.035, -0.012), (PLATE_R - 0.004, -0.012), (PLATE_R, -0.008), (PLATE_R, -0.002),
        (PLATE_R - 0.004, 0.0), (0.0, 0.0)]
    pl = K.lathe(prof, 56, closed=False)
    plate.add(pl, K.xform(tuple(TURN)), seed=0.25)
    # A grip knob near the rim, to turn it by hand.
    knob = K.cylinder(0.012, 0.014, 0.03, 12)
    K.bevel(knob, 0.003, 1)
    plate.add(knob, K.xform(tuple(TURN + Vector((0.0, 0.015, PLATE_R - 0.025)))), seed=0.26)
    plate.commit("rb_turntable", 40, origin=tuple(TURN))
    mat = K.Part()
    ring = K.lathe([(0.0, 0.0), (PLATE_R - 0.012, 0.0), (PLATE_R - 0.012, 0.004), (0.0, 0.004)], 56, closed=False)
    mat.add(ring, K.xform(tuple(TURN)), seed=0.27)
    mat.commit("rb_mat", 40, origin=tuple(TURN))


def polisher():
    motor = K.Part()
    steel = K.Part()
    buff = K.Part()
    comp = K.Part()
    # Cast foot on the bench, a neck, and the motor body along x.
    foot = K.box((0.2, 0.02, 0.13))
    K.bevel(foot, 0.006, 2)
    motor.add(foot, K.xform((POLISH.x, TOP + 0.01, POLISH.z)), seed=0.4)
    neck = K.cylinder(0.035, 0.05, 0.07, 16)
    K.bevel(neck, 0.004, 1)
    motor.add(neck, K.xform((POLISH.x, TOP + 0.055, POLISH.z)), seed=0.41)
    body = K.lathe([(0.0, -0.11), (0.06, -0.11), (0.072, -0.1), (0.075, -0.08), (0.075, 0.08), (0.072, 0.1), (0.06, 0.11), (0.0, 0.11)],
        40, closed=False)
    motor.add(body, K.xform(tuple(POLISH), K.rot_z(math.pi / 2)), seed=0.42)
    # Cooling ribs round the body.
    for k in range(7):
        x = -0.06 + k * 0.02
        motor.add(K.torus(0.075, 0.003, 40, 6), K.xform(tuple(POLISH + Vector((x, 0, 0))), K.rot_z(math.pi / 2)), seed=0.43)
    # Switch box on the front of the foot with a toggle.
    sw = K.box((0.06, 0.045, 0.03))
    K.bevel(sw, 0.004, 1)
    motor.add(sw, K.xform((POLISH.x, TOP + 0.04, POLISH.z + 0.075)), seed=0.44)
    steel.add(K.cylinder(0.004, 0.004, 0.022, 8), K.xform((POLISH.x, TOP + 0.06, POLISH.z + 0.098), K.rot_x(0.5)), seed=0.45)
    # Cable out of the back down behind the bench.
    path = [POLISH + Vector((0.0, -0.05, -0.07)), POLISH + Vector((0.0, -0.12, -0.12)), Vector((POLISH.x, TOP + 0.005, -SZ / 2 + 0.01)),
        Vector((POLISH.x - 0.02, TOP - 0.05, -SZ / 2 - 0.02)), Vector((POLISH.x - 0.05, 0.2, -SZ / 2 - 0.03))]
    motor.add(K.tube(path, 0.0045, 8), seed=0.46)
    for side in (-1, 1):
        # Tapered spindle, nut and flange, and the cloth wheel: thin discs, a little ragged at the rim.
        x0 = POLISH.x + side * 0.11
        spin = K.cylinder(0.006, 0.01, 0.14, 12)
        steel.add(spin, K.xform(tuple(Vector((x0 + side * 0.07, POLISH.y, POLISH.z))), K.rot_z(math.pi / 2)), seed=0.5)
        wx = x0 + side * (0.05 + BUFF_W / 2)
        for f in (-1, 1):
            fl = K.cylinder(0.028, 0.028, 0.004, 20)
            steel.add(fl, K.xform((wx + f * (BUFF_W / 2 + 0.002), POLISH.y, POLISH.z), K.rot_z(math.pi / 2)), seed=0.51)
        nut = K.cylinder(0.012, 0.012, 0.01, 6)
        steel.add(nut, K.xform((wx + side * (BUFF_W / 2 + 0.009), POLISH.y, POLISH.z), K.rot_z(math.pi / 2)), seed=0.52)
        n = 10
        for k in range(n):
            r = BUFF_R * (1.0 - 0.03 * random.random())
            disc = K.cylinder(r, r, BUFF_W / n * 0.92, 48)
            K.jitter(disc, 0.0018, 60.0, seed=k + side * 10)
            buff.add(disc, K.xform((wx - BUFF_W / 2 + BUFF_W * (k + 0.5) / n, POLISH.y, POLISH.z), K.rot_z(math.pi / 2)),
                seed=random.random(), axis=(1, 0, 0))
        if side == 1:
            # The brown compound worked into the outer face and rim of the right wheel.
            stain = K.lathe([(0.0, 0.0), (BUFF_R + 0.0012, 0.0), (BUFF_R + 0.0012, 0.012), (0.0, 0.012)], 48, closed=False)
            K.jitter(stain, 0.0012, 50.0, seed=3.0)
            comp.add(stain, K.xform((wx + BUFF_W / 2 - 0.012, POLISH.y, POLISH.z), K.rot_z(-math.pi / 2)), seed=0.6)
    motor.commit("rb_motor", 35)
    steel.commit("rb_steel_polisher", 35)
    buff.commit("rb_buff", 50)
    comp.commit("rb_compound", 50)


def tools():
    steel = K.Part()
    handles = K.Part()
    bristles = K.Part()
    # Wire brush: a curved wooden handle, a steel back plate, rows of wire tufts.
    bx, bz = TOOLS_X - 0.08, 0.22
    handle = K.box((0.26, 0.02, 0.035))
    K.bevel(handle, 0.008, 2)
    handles.add(handle, K.xform((bx, TOP + 0.03, bz), K.rot_y(0.35)), seed=0.7, axis=(1, 0, 0))
    plate = K.box((0.15, 0.003, 0.03))
    steel.add(plate, K.xform((bx - 0.03 * math.cos(0.35), TOP + 0.0185, bz + 0.03 * math.sin(0.35)), K.rot_y(0.35)), seed=0.71, axis=(1, 0, 0))
    for i in range(14):
        for j in range(3):
            lx = -0.065 + i * 0.01 - 0.03
            lz = -0.01 + j * 0.01
            tuft = K.cylinder(0.0025, 0.0032, 0.018, 5)
            K.jitter(tuft, 0.0006, 200.0, seed=i * 3 + j)
            c, s = math.cos(0.35), math.sin(0.35)
            steel_pos = (bx + lx * c + lz * s, TOP + 0.009, bz - lx * s + lz * c)
            bristles.add(tuft, K.xform(steel_pos), seed=random.random())
    # Planishing hammer: a polished head with one round and one flat face, a slim handle.
    hx, hz = TOOLS_X + 0.16, 0.1
    head = K.cylinder(0.016, 0.016, 0.11, 20)
    K.bevel(head, 0.004, 2)
    steel.add(head, K.xform((hx, TOP + 0.017, hz - 0.12), K.rot_x(math.pi / 2)), seed=0.72)
    steel.add(K.sphere(0.017, 16, 8), K.xform((hx, TOP + 0.017, hz - 0.12 + 0.055), scale=(1, 1, 0.45)), seed=0.72)
    hh = K.box((0.024, 0.02, 0.3))
    K.bevel(hh, 0.008, 2)
    handles.add(hh, K.xform((hx, TOP + 0.012, hz + 0.04)), seed=0.73, axis=(0, 0, 1))
    # Dolly: a heavy steel block with one crowned face.
    dolly = K.box((0.09, 0.05, 0.06))
    K.bevel(dolly, 0.012, 3)
    steel.add(dolly, K.xform((TOOLS_X + 0.02, TOP + 0.025, 0.02), K.rot_y(0.2)), seed=0.74)
    steel.commit("rb_steel", 35)
    handles.commit("rb_handles", 35)
    bristles.commit("rb_bristles", 60)


def tins_and_rags():
    tins = K.Part()
    # On the shelf: tins of polish, a jar of compound sticks, a can of solvent.
    y = TOP + 0.14
    z = -SZ / 2 + 0.08
    for x, r, h in ((-0.25, 0.035, 0.03), (-0.15, 0.045, 0.06), (0.02, 0.05, 0.12), (0.16, 0.03, 0.09), (0.33, 0.04, 0.045),
            (0.66, 0.055, 0.16)):
        can = K.lathe([(0.0, 0.0), (r - 0.002, 0.0), (r, 0.002), (r, h - 0.004), (r - 0.003, h), (r - 0.005, h), (r - 0.005, h - 0.002),
            (0.0, h - 0.002)], 28, closed=False)
        tins.add(can, K.xform((x, y, z + random.uniform(-0.02, 0.02))), seed=random.random())
    # A flat tin of polish on the bench beside the tools, lid leaning against it.
    tins.add(K.lathe([(0.0, 0.0), (0.04, 0.0), (0.04, 0.022), (0.0, 0.022)], 28, closed=False), K.xform((TOOLS_X + 0.2, TOP, -0.15)), seed=0.8)
    lid = K.lathe([(0.0, 0.0), (0.042, 0.0), (0.042, 0.01), (0.0, 0.01)], 28, closed=False)
    tins.add(lid, K.xform((TOOLS_X + 0.27, TOP + 0.041, -0.17), K.rot_z(-1.3)), seed=0.81)
    tins.commit("rb_tins", 35)
    rags = K.Part()
    # Two folded rags: soft slabs with wrinkles.
    for x, z, a in ((TOOLS_X + 0.05, -0.2, 0.3), (-0.3, 0.2, -0.2)):
        rag = K.box((0.2, 0.025, 0.16))
        bm = rag
        import bmesh
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=6, use_grid_fill=True)
        K.jitter(bm, 0.006, 18.0, seed=x * 10)
        K.bevel(bm, 0.004, 1)
        rags.add(bm, K.xform((x, TOP + 0.013, z), K.rot_y(a)), seed=random.random(), axis=(1, 0, 0))
    rags.commit("rb_rags", 60)


def lamp():
    part = K.Part()
    bulb = K.Part()
    base = Vector((0.42, TOP + 0.05, -SZ / 2 - 0.02))
    elbow = Vector((0.36, TOP + 0.62, -SZ / 2 + 0.02))
    head = Vector((TURN.x + 0.12, TOP + 0.62, TURN.z - 0.06))
    for a, b in ((base, elbow), (elbow, head)):
        for off in (-0.012, 0.012):
            o = Vector((0, 0, off)) if abs((b - a).z) < abs((b - a).x) else Vector((off, 0, 0))
            part.add(K.tube([a + o, b + o], 0.006, 8), seed=random.random())
    for joint in (base, elbow, head):
        part.add(K.cylinder(0.018, 0.018, 0.035, 16), K.xform(tuple(joint), K.rot_x(math.pi / 2)), seed=0.9)
    # The spring along the lower arm.
    d = elbow - base
    pts = []
    for k in range(80):
        t = 0.15 + 0.6 * k / 79
        a = k * 0.9
        pts.append(base + d * t + Vector((math.cos(a) * 0.008, 0, math.sin(a) * 0.008)) + Vector((0.02, 0, 0)))
    part.add(K.tube(pts, 0.0016, 5), seed=0.91)
    # The shade: a cone opening downwards and a little forward, a rolled rim.
    shade = K.lathe([(0.03, 0.0), (0.032, -0.02), (0.06, -0.09), (0.085, -0.15), (0.088, -0.152), (0.083, -0.148), (0.057, -0.088),
        (0.028, -0.018), (0.026, 0.0)], 40, closed=True)
    part.add(shade, K.xform(tuple(head + Vector((0.0, -0.01, 0.0))), K.rot_x(0.35)), seed=0.92)
    part.commit("rb_lamp", 35)
    bulb.add(K.sphere(0.028, 16, 8), K.xform(tuple(head + Vector((0.0, -0.08, 0.025)))), seed=0.95)
    bulb.commit("rb_bulb", 60)


top()
frame()
turntable()
polisher()
tools()
tins_and_rags()
lamp()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/restore_bench.py)")
print("wrote", OUT)
