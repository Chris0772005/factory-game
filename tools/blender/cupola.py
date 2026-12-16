"""The cupola furnace of the iron hall (game/scripts/foundry/iron/cupola_furnace.gd), the parts that were boxes and
tubes: modelled in Blender. The shaft, its hoops, wind box, rivets and plates stay as the game builds them
(MachineDetail lines up with those radii).

Storyboard (stage U25, decided by Claude on the user's standing instruction of 15.12.2026; a cupola as it stood
in small iron foundries, compared with the furnaces and casting machines of Blacksmith Master and Forge
Industry): the shaft stands on four rolled H-beam columns with base plates and a ring girder; the
bottom is two drop doors on hinges, held shut by a prop with a screw jack; at the charging floor a riveted
charging chute with a sloped lip opens into the shaft; on top a spark arrester of wire mesh under a conical
hood on four stays; the tap runs into a cast-iron trough of U section, lined with fire clay, with a lip at its
end; the skip bucket is a tapered steel bucket with a bail and four flanged wheels, on rails of channel.

Frame as in the game (CupolaFurnace local): y up from the floor, the tap on +Z, the skip and charging door on +X,
the blower on -X. Objects:

  cupola_columns, cupola_bottom (ring girder, drop doors, prop), cupola_chute, cupola_chute_dark (the
  opening's inside), cupola_mesh (arrester screen), cupola_hood, cupola_trough (cast iron), cupola_trough_clay,
  cupola_skip (bucket, origin at its centre as the game moves it), cupola_skip_wheels, cupola_rail (one metre
  of channel along +Y from the origin, the game stretches it)

    PYTHONPATH=<bpy env> python3 tools/blender/cupola.py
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
R = 0.72            # SHAFT_RADIUS
H = 4.6             # SHAFT_HEIGHT
BASE = 0.7          # the shaft's bottom
DOOR = Vector((R + 0.05, H - 0.7, -0.1))
TROUGH_START = Vector((0.0, 2.22, R))
TROUGH_END = Vector((0.0, 2.05, 1.42))
# The skip's rails (as CupolaFurnace builds them): from beside the charging box up past the charging door.
RAIL_FOOT = Vector((1.35 + 0.95 / 2 + 0.08, 0.0, 0.0))
RAIL_TOP = Vector((R + 0.17, H - 0.4, 0.0))
RAIL_DIR = (RAIL_TOP - RAIL_FOOT).normalized()
SKIP_WHEEL = Vector((-0.35, -0.08, 0.0))   # CupolaFurnace.SKIP_WHEEL: the lower wheels from the bucket's centre


def bx(size, pos, bev=0.004, rot=None, seg=1):
    b = K.box(size)
    if bev:
        K.bevel(b, bev, seg)
    return b, K.xform(pos, rot)


def h_beam(height, d=0.14, w=0.14, tf=0.012, tw=0.008):
    """An H column along +Y from 0, web along X (the game turns it)."""
    outline = [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, -d / 2 + tf), (tw / 2, -d / 2 + tf), (tw / 2, d / 2 - tf),
        (w / 2, d / 2 - tf), (w / 2, d / 2), (-w / 2, d / 2), (-w / 2, d / 2 - tf), (-tw / 2, d / 2 - tf),
        (-tw / 2, -d / 2 + tf), (-w / 2, -d / 2 + tf)]
    pr = K.prism(outline, height)
    K.bevel(pr, 0.002, 1, 30)
    return pr, K.xform((0, height / 2, 0), K.rot_x(-math.pi / 2))


def build():
    random.seed(25)
    K.reset()

    # ---- columns: four H-beams at 45 deg under the shaft (the foot plates and bolts are the game's).
    col = K.Part()
    for k in range(4):
        a = math.pi * 0.25 + k * math.pi * 0.5
        at = Vector((math.sin(a) * (R - 0.1), 0, math.cos(a) * (R - 0.1)))
        pr, m = h_beam(BASE - 0.056)  # up to the girder's lower flange (0.66)
        col.add(pr, K.xform(tuple(at + Vector((0, 0.016, 0))), K.rot_y(a)) @ m, seed=0.1 + k * 0.02)
    col.commit("cupola_columns", 35)

    # ---- bottom: ring girder (an angle round the shaft), a bottom ring, two drop doors and the prop.
    bot = K.Part()
    girder = K.lathe([(R - 0.06, BASE - 0.04), (R + 0.03, BASE - 0.04), (R + 0.03, BASE - 0.028), (R - 0.048, BASE - 0.028),
        (R - 0.048, BASE + 0.02), (R - 0.06, BASE + 0.02)], 48)
    bot.add(girder, seed=0.2)
    ring = K.lathe([(R - 0.3, BASE - 0.02), (R - 0.06, BASE - 0.02), (R - 0.06, BASE), (R - 0.3, BASE)], 40)
    bot.add(ring, seed=0.21)
    rd = R - 0.27   # 3 cm under the bottom ring (its inner edge is at R - 0.3)
    for s in (-1, 1):
        # A half disc of 12 mm plate with two ribs. Hinged at its rim (+-x) under the ring, it swings down when
        # the prop is knocked away; the straight edges meet in the middle over the prop.
        pts = [(s * rd * math.cos(t), rd * math.sin(t)) for t in [math.pi / 2 - math.pi * i / 16 for i in range(17)]]
        pts = [(s * abs(x), z) for x, z in pts]
        door = K.prism(pts if s > 0 else pts[::-1], 0.012)
        bot.add(door, K.xform((0, BASE - 0.026, 0), K.rot_x(math.pi / 2)), seed=0.22)
        for z in (-0.12, 0.12):
            rib, m = bx((rd - 0.06, 0.03, 0.012), (s * (rd / 2), BASE - 0.047, z), 0.002)
            bot.add(rib, m, seed=0.22)
        for z in (-0.2, 0.0, 0.2):
            hinge = K.cylinder(0.018, 0.018, 0.07, 12)
            hx = math.sqrt(rd * rd - z * z) - 0.012
            bot.add(hinge, K.xform((s * hx, BASE - 0.038, z), K.rot_x(math.pi / 2)), seed=0.23)
    # Prop under the middle: a pipe with a screw jack and a foot.
    prop = K.cylinder(0.04, 0.04, BASE - 0.192, 14)
    bot.add(prop, K.xform((0, (BASE - 0.192) / 2 + 0.03, 0)), seed=0.24)
    jack = K.lathe([(0.0, 0.0), (0.06, 0.0), (0.06, 0.02), (0.022, 0.03), (0.022, 0.1), (0.07, 0.11), (0.07, 0.13), (0.0, 0.13)], 16)
    bot.add(jack, K.xform((0, BASE - 0.162, 0)), seed=0.24)  # its head bears on the doors (0.668)
    pad = K.cylinder(0.11, 0.11, 0.02, 16)
    bot.add(pad, K.xform((0, 0.01, 0)), seed=0.24)
    bot.commit("cupola_bottom", 35)

    # ---- charging chute on +X: a riveted box with a sloped lip, open to the shaft.
    ch = K.Part()
    w, hgt, depth = 0.62, 0.55, 0.42
    x0 = R - 0.06
    cz = DOOR.z
    cy = DOOR.y + 0.05
    xm = x0 + depth   # the mouth
    def at_shell(z):
        # Where the chute's back edge meets the round shell (the chute is off centre: its -Z side is further in).
        return math.sqrt(R * R - z * z) - 0.01
    for s in (-1, 1):
        xb = at_shell(cz + s * w / 2)
        cheek = K.prism([(xb, -hgt / 2), (xm, -hgt / 2 + 0.12), (xm + 0.06, hgt / 2 - 0.02), (xb, hgt / 2)], 0.01)
        K.bevel(cheek, 0.002, 1, 30)
        ch.add(cheek, K.xform((0, cy, cz + s * w / 2)), seed=0.3)
    xr = at_shell(cz - w / 2 - 0.01)
    roof, m = bx((xm - xr, 0.01, w + 0.02), ((xm + xr) / 2, cy + hgt / 2, cz), 0.002)
    ch.add(roof, m, seed=0.3)
    lip_len = math.hypot(depth + 0.06, 0.12)
    lip, m = bx((lip_len, 0.01, w), (x0 + (depth + 0.06) / 2, cy - hgt / 2 + 0.06, cz), 0.002, K.rot_z(math.atan2(0.12, depth + 0.06)))
    ch.add(lip, m, seed=0.31)
    # Angle frame round the mouth and the flange where the chute meets the shell.
    for s in (-1, 1):
        f, m = bx((0.04, hgt + 0.08, 0.04), (x0 + depth + 0.04, cy + 0.02, cz + s * (w / 2 + 0.01)), 0.004)
        ch.add(f, m, seed=0.32)
        f, m = bx((0.03, hgt + 0.1, 0.06), (at_shell(cz + s * (w / 2 + 0.03)) + 0.005, cy, cz + s * (w / 2 + 0.03)), 0.004)
        ch.add(f, m, seed=0.32)
    f, m = bx((0.04, 0.04, w + 0.1), (x0 + depth + 0.02, cy + hgt / 2 + 0.02, cz), 0.004)
    ch.add(f, m, seed=0.32)
    ch.commit("cupola_chute", 35)
    dark = K.Part()
    # A curved plate just proud of the shell: reads as the opening.
    a0 = math.acos((cz + (w / 2 - 0.02)) / (R + 0.006))
    a1 = math.acos((cz - (w / 2 - 0.02)) / (R + 0.006))
    y0, y1 = cy - (hgt - 0.04) / 2, cy + (hgt - 0.04) / 2
    back = K.lathe([(R + 0.004, y0), (R + 0.008, y0), (R + 0.008, y1), (R + 0.004, y1)], 12, arc=a1 - a0, start=a0)
    dark.add(back, seed=0.33)
    dark.commit("cupola_chute_dark", 35)

    # ---- spark arrester: a mesh screen on the cap, a cone hood on four stays.
    mesh = K.Part()
    # Standing on the lining's edge (R - 0.18) up into the hood.
    screen = K.lathe([(R - 0.185, H), (R - 0.18, H), (R - 0.18, H + 0.33), (R - 0.185, H + 0.33)], 32)
    mesh.add(screen, seed=0.4)
    mesh.commit("cupola_mesh", 35)
    hood = K.Part()
    cone = K.lathe([(0.0, H + 0.46), (R - 0.05, H + 0.3), (R + 0.02, H + 0.27), (R + 0.02, H + 0.285), (R - 0.04, H + 0.315),
        (0.0, H + 0.476)], 40)
    hood.add(cone, seed=0.41)
    band = K.lathe([(R - 0.205, H + 0.3), (R - 0.16, H + 0.3), (R - 0.16, H + 0.345), (R - 0.205, H + 0.345)], 32)
    hood.add(band, seed=0.42)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        p0 = Vector((math.sin(a) * (R - 0.18), H - 0.02, math.cos(a) * (R - 0.18)))
        p1 = Vector((math.sin(a) * (R - 0.1), H + 0.326, math.cos(a) * (R - 0.1)))
        # Flat bar leaning out with the hood: its width along the shell's tangent.
        yv = (p1 - p0).normalized()
        xv = Vector((math.cos(a), 0, -math.sin(a)))
        zv = xv.cross(yv)
        from mathutils import Matrix
        stay, m = bx((0.05, (p1 - p0).length, 0.008), tuple((p0 + p1) / 2), 0.002, Matrix((xv, yv, zv)).transposed())
        hood.add(stay, m, seed=0.43)
    hood.commit("cupola_hood", 35)

    # ---- tap trough: cast iron U, lined with clay, a lip at the end.
    run = TROUGH_END - TROUGH_START
    L = run.length + 0.1
    along = run.normalized()
    yaw = math.atan2(along.x, along.z)
    pitch = math.asin(-along.y)
    m_tr = K.xform(tuple((TROUGH_START + TROUGH_END) / 2)) @ K.rot_y(yaw).to_4x4() @ K.rot_x(pitch).to_4x4()
    tr = K.Part()
    u = [(-0.2, -0.09), (0.2, -0.09), (0.2, 0.1), (0.17, 0.1), (0.17, -0.06), (-0.17, -0.06), (-0.17, 0.1), (-0.2, 0.1)]
    shell = K.prism(u, L)
    K.bevel(shell, 0.006, 2, 30)
    tr.add(shell, m_tr, seed=0.5)
    for k in range(4):
        rib, m = bx((0.43, 0.03, 0.02), (0, -0.075, -L / 2 + 0.08 + k * (L - 0.16) / 3), 0.003)
        tr.add(rib, m_tr @ m, seed=0.5)
    lip = K.prism([(-0.17, -0.06), (0.17, -0.06), (0.06, -0.02), (-0.06, -0.02)], 0.08)
    tr.add(lip, m_tr @ K.xform((0, 0.0, L / 2 + 0.03)), seed=0.51)
    tr.commit("cupola_trough", 35)
    clay = K.Part()
    lining = K.prism([(-0.17, -0.06), (0.17, -0.06), (0.17, 0.06), (0.12, 0.06), (0.07, -0.01), (-0.07, -0.01), (-0.12, 0.06), (-0.17, 0.06)], L - 0.02)
    K.bevel(lining, 0.008, 2, 25)
    K.jitter(lining, 0.003, 20, 0.5)
    clay.add(lining, m_tr, seed=0.55)
    clay.commit("cupola_trough_clay", 30)

    # ---- skip bucket (origin at its centre, 0.5 x 0.3 x 0.55 envelope) with bail and wheels.
    sk = K.Part()
    bw, bh, bd = 0.5, 0.3, 0.55
    outline = [(-bw / 2 + 0.05, -bh / 2), (bw / 2 - 0.05, -bh / 2), (bw / 2, bh / 2), (-bw / 2, bh / 2)]
    for s in (-1, 1):
        side = K.prism(outline, 0.008)
        sk.add(side, K.xform((0, 0, s * (bd / 2 - 0.004))), seed=0.6)
    for s in (-1, 1):
        slope = math.atan2(0.05, bh)
        wall, m = bx((0.008, math.hypot(bh, 0.05), bd), (s * (bw / 2 - 0.025), 0, 0), 0.002, K.rot_z(-s * slope))
        sk.add(wall, m, seed=0.6)
    floor, m = bx((bw - 0.1, 0.008, bd), (0, -bh / 2 + 0.004, 0), 0.002)
    sk.add(floor, m, seed=0.6)
    for s in (-1, 1):
        rim, m = bx((0.03, 0.03, bd + 0.02), (s * (bw / 2 + 0.005), bh / 2 - 0.005, 0), 0.004)
        sk.add(rim, m, seed=0.61)
        rim, m = bx((bw + 0.04, 0.03, 0.03), (0, bh / 2 - 0.005, s * (bd / 2 + 0.005)), 0.004)
        sk.add(rim, m, seed=0.61)
        # Trunnion plates for the bail and the axle boxes.
        tp, m = bx((0.1, 0.12, 0.012), (0, 0.04, s * (bd / 2 + 0.01)), 0.003)
        sk.add(tp, m, seed=0.62)
    path = [Vector((0, 0.04, -(bd / 2 + 0.03)))]
    for i in range(1, 12):
        t = i / 12
        a = math.pi * t
        path.append(Vector((0, 0.04 + math.sin(a) * 0.32, -math.cos(a) * (bd / 2 + 0.03))))
    path.append(Vector((0, 0.04, bd / 2 + 0.03)))
    sk.add(K.tube(path, 0.016, 8), seed=0.63)
    sk.commit("cupola_skip", 35)
    # The bucket hangs upright on two side frames on its -X side; their wheels (two pairs, one above the other
    # along the incline) run on the rails at z +-0.34 (CupolaFurnace.SKIP_WHEEL).
    wh = K.Part()
    lo = SKIP_WHEEL
    hi = SKIP_WHEEL + RAIL_DIR * 0.3
    for sz in (-1, 1):
        for c in (lo, hi):
            w = K.lathe([(0.0, -0.02), (0.055, -0.02), (0.06, -0.012), (0.045, -0.008), (0.045, 0.02), (0.0, 0.02)], 20)
            # The flange on the inner side, towards the bucket.
            wh.add(w, K.xform((c.x, c.y, sz * 0.34), K.rot_x(math.pi / 2 if sz > 0 else -math.pi / 2)), seed=0.64)
            axle = K.cylinder(0.014, 0.014, 0.08, 10)
            wh.add(axle, K.xform((c.x, c.y, sz * 0.30), K.rot_x(math.pi / 2)), seed=0.64)
        # Side frame: a bar from wheel to wheel, and two struts to the bucket's side plate.
        z = sz * 0.282
        wh.add(K.tube([Vector((lo.x, lo.y, z)), Vector((hi.x, hi.y, z))], 0.016, 8), seed=0.65)
        wh.add(K.tube([Vector((lo.x, lo.y, z)), Vector((-bw / 2 + 0.06, -bh / 2 + 0.03, z))], 0.014, 8), seed=0.65)
        wh.add(K.tube([Vector((hi.x, hi.y, z)), Vector((-bw / 2 + 0.01, bh / 2 - 0.04, z))], 0.014, 8), seed=0.65)
    wh.commit("cupola_skip_wheels", 35)

    # ---- one metre of rail: a channel along +Y (the game stretches and turns it).
    rl = K.Part()
    c = [(-0.04, -0.03), (0.04, -0.03), (0.04, -0.022), (-0.032, -0.022), (-0.032, 0.022), (0.04, 0.022), (0.04, 0.03), (-0.04, 0.03)]
    pr = K.prism(c, 1.0)
    K.bevel(pr, 0.0015, 1, 30)
    rl.add(pr, K.xform((0, 0.5, 0), K.rot_x(-math.pi / 2)), seed=0.7)
    rl.commit("cupola_rail", 35)

    K.stats()
    K.export_glb(OUT / "cupola.glb", "Molten Mates, made in Blender (tools/blender/cupola.py)")


if __name__ == "__main__":
    build()
