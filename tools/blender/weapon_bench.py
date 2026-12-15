"""The side-business workbench in the scrap hall (game/scripts/foundry/stations/workbench.gd), modelled in
Blender.

Storyboard (approved by the user, 15.12.2026): a heavy bench of thick planks with through tenons and wedges;
a pegboard behind it with tools on hooks and their outlines painted on the board; a cast vise and a small
anvil on a wooden stump (Blacksmith Master's and Medieval Blacksmith's workshops as the comparison).

Sizes are those of Workbench (SIZE 2.4 x 0.95 x 0.8, faces +Z, top at 0.95; the board stood 1.0..2.1 high
at the back). The stump stands right of the bench (the station adds its collider). Objects:

  wb_timber (top, legs, aprons, stretchers, shelf, pegboard uprights)  wb_board (pegboard panel)
  wb_holes (the dark holes)  wb_paint (painted outlines)  wb_steel (tools' steel, hooks, bar and plate on
  the bench)  wb_handles (tools' wooden handles)  wb_vise (painted cast iron)  wb_vise_steel (jaws, spindle,
  tommy bar)  wb_anvil  wb_stump

    PYTHONPATH=<bpy env> python3 tools/blender/weapon_bench.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/weapon_bench.glb"

SX, TOP, SZ = 2.4, 0.95, 0.8
TOP_T = 0.09
LEG = 0.1
LEG_X, LEG_Z = SX / 2 - 0.1, SZ / 2 - 0.1
BACK = -0.355          # back edge of the top; the pegboard's face stands here
BOARD_Y0, BOARD_Y1 = 1.0, 2.1
BOARD_T = 0.006
STUMP = Vector((SX / 2 + 0.33, 0, 0.12))
STUMP_R, STUMP_H = 0.17, 0.55

random.seed(31)
K.reset()


def timber():
    part = K.Part()
    # Top: three thick planks along x, a hair apart, butted to the pegboard at the back.
    depth = SZ / 2 - BACK
    w = depth / 3
    for i in range(3):
        z = BACK + w * (i + 0.5)
        p = K.plank((SX, TOP_T, w - 0.003), seed=i * 2.3, warp=0.0015, rough=0.0005, cuts=40, split_ends=0.002)
        part.add(p, K.xform((0, TOP - TOP_T / 2, z)), seed=random.random(), axis=(1, 0, 0))
    leg_h = TOP - TOP_T
    for sx in (-1, 1):
        for sz in (-1, 1):
            leg = K.plank((leg_h, LEG, LEG), seed=sx * 3 + sz, warp=0.001, rough=0.0005, cuts=8, ease=0.008)
            part.add(leg, K.xform((sx * LEG_X, leg_h / 2, sz * LEG_Z), K.rot_z(math.pi / 2)), seed=random.random(), axis=(1, 0, 0))
    # Long aprons under the top and long stretchers low down: their tenons go through the end legs and
    # stand proud, a wedge driven into each.
    for sz in (-1, 1):
        for y, h, t in ((TOP - TOP_T - 0.065, 0.12, 0.04), (0.2, 0.08, 0.05)):
            ln = 2 * LEG_X + LEG + 0.05
            ap = K.plank((ln, h, t), seed=sz * 5 + y, warp=0.002, cuts=30, split_ends=0.002)
            zc = sz * (LEG_Z + (LEG / 2 + t / 2 if h > 0.1 else 0))
            part.add(ap, K.xform((0, y, zc)), seed=random.random(), axis=(1, 0, 0))
            for sx in (-1, 1):
                wedge = K.prism([(-0.004, -h * 0.4), (0.004, -h * 0.4), (0.0015, h * 0.4), (-0.0015, h * 0.4)], t * 0.7)
                part.add(wedge, K.xform((sx * (LEG_X + LEG / 2 + 0.015), y, zc)), seed=random.random(), axis=(0, 1, 0))
    # End aprons and stretchers between the legs (pegged, the pegs show on the end faces).
    for sx in (-1, 1):
        for y, h, t in ((TOP - TOP_T - 0.065, 0.12, 0.04), (0.2, 0.08, 0.05)):
            ea = K.plank((2 * LEG_Z - LEG + 0.002, h, t), seed=sx * 11 + y, warp=0.001, cuts=12)
            part.add(ea, K.xform((sx * LEG_X, y, 0), K.rot_y(math.pi / 2)), seed=random.random(), axis=(1, 0, 0))
            for sz in (-1, 1):
                pg = K.cylinder(0.008, 0.008, 0.012, 10)
                K.bevel(pg, 0.0015, 1)
                part.add(pg, K.xform((sx * (LEG_X + LEG / 2 + 0.002), y, sz * (LEG_Z - 0.02)), K.rot_z(math.pi / 2)),
                    seed=random.random())
    # Shelf: four boards along x on the end stretchers.
    for i in range(4):
        z = -0.18 + i * 0.12 + random.uniform(-0.004, 0.004)
        sh = K.plank((2 * LEG_X + 0.04, 0.022, 0.115), seed=20 + i, warp=0.003, rough=0.0007, split_ends=0.003)
        part.add(sh, K.xform((0, 0.2 + 0.04 + 0.011, z), K.rot_y(math.radians(random.uniform(-0.6, 0.6)))),
            seed=random.random(), axis=(1, 0, 0))
    # Pegboard uprights: bolted to the back legs, up past the board; a rail along the board's top.
    for sx in (-1, 1):
        up = K.plank((BOARD_Y1 + 0.03 - 0.45, 0.06, 0.04), seed=sx * 17, warp=0.001, cuts=16)
        part.add(up, K.xform((sx * LEG_X, (BOARD_Y1 + 0.03 + 0.45) / 2, BACK - BOARD_T - 0.02), K.rot_z(math.pi / 2)),
            seed=random.random(), axis=(1, 0, 0))
    rail = K.plank((SX - 0.02, 0.045, 0.03), seed=40, warp=0.0, cuts=30)
    part.add(rail, K.xform((0, BOARD_Y1 + 0.0225, BACK + 0.015)), seed=random.random(), axis=(1, 0, 0))
    part.commit("wb_timber", 35)


# ------------------------------------------------------------------ pegboard and its tools

HOLE = 0.038


def board():
    b = K.Part()
    panel = K.box((SX - 0.04, BOARD_Y1 - BOARD_Y0, BOARD_T))
    K.bevel(panel, 0.001, 1)
    b.add(panel, K.xform((0, (BOARD_Y0 + BOARD_Y1) / 2, BACK - BOARD_T / 2)), seed=0.5, axis=(1, 0, 0))
    b.commit("wb_board", 35)
    holes = K.Part()
    nx = int((SX - 0.1) / HOLE)
    ny = int((BOARD_Y1 - BOARD_Y0 - 0.06) / HOLE)
    for i in range(nx):
        for j in range(ny):
            x = -(nx - 1) * HOLE / 2 + i * HOLE
            y = BOARD_Y0 + 0.03 + HOLE / 2 + j * HOLE
            d = K.lathe([(0.0, 0.0), (0.0032, 0.0)], 6, closed=False)
            holes.add(d, K.xform((x, y, BACK + 0.0001), K.rot_x(math.pi / 2)), seed=0.1)
    holes.commit("wb_holes", 60)


def snap(x, y):
    """The hole nearest to (x, y) on the board."""
    nx = int((SX - 0.1) / HOLE)
    x0 = -(nx - 1) * HOLE / 2
    y0 = BOARD_Y0 + 0.03 + HOLE / 2
    return x0 + round((x - x0) / HOLE) * HOLE, y0 + round((y - y0) / HOLE) * HOLE


def offset(outline, margin):
    """The outline grown by `margin` (vertices moved along their corner bisectors; fine for these shapes)."""
    n = len(outline)
    area = sum(outline[i][0] * outline[(i + 1) % n][1] - outline[(i + 1) % n][0] * outline[i][1] for i in range(n))
    s = 1 if area > 0 else -1
    out = []
    for i in range(n):
        p0, p1, p2 = Vector(outline[i - 1]), Vector(outline[i]), Vector(outline[(i + 1) % n])
        e0 = (p1 - p0).normalized()
        e1 = (p2 - p1).normalized()
        n0 = Vector((e0.y, -e0.x)) * s
        n1 = Vector((e1.y, -e1.x)) * s
        bis = n0 + n1
        if bis.length < 1e-6:
            bis = n0
        bis.normalize()
        k = margin / max(bis.dot(n0), 0.35)
        out.append(tuple(p1 + bis * k))
    return out


class Tools:
    def __init__(self):
        self.steel = K.Part()
        self.wood = K.Part()
        self.paint = K.Part()

    def shape(self, outline, depth, at, rot, part, axis=(1, 0, 0), proud=0.0):
        """A flat piece: `outline` (x, y) in the board's plane around `at`, turned by `rot` (rad, in the
        board), `depth` thick, standing `proud` in front of the board; its painted outline behind it."""
        c, s = math.cos(rot), math.sin(rot)
        pts = [(at[0] + x * c - y * s, at[1] + x * s + y * c) for x, y in outline]
        piece = K.prism(pts, depth)
        part.add(piece, K.xform((0, 0, BACK + proud + depth / 2)), seed=random.random(), axis=axis)
        sil = K.prism(offset(pts, 0.007), 0.0006)
        self.paint.add(sil, K.xform((0, 0, BACK + 0.0003)), seed=0.2)

    def hook(self, x, y, reach=0.05, up=0.018):
        hx, hy = snap(x, y)
        path = [(hx, hy, BACK - 0.004), (hx, hy, BACK + 0.004), (hx, hy - 0.004, BACK + 0.012), (hx, hy - 0.006, BACK + reach),
            (hx, hy - 0.006 + up, BACK + reach + 0.006)]
        self.steel.add(K.tube(path, 0.0022, 6), seed=0.3)
        return hx, hy

    def commit(self):
        self.steel.commit("wb_steel", 40)
        self.wood.commit("wb_handles", 40)
        self.paint.commit("wb_paint", 30)


def rect(w, h):
    return [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]


def hang_tools(t):
    # A hammer, head up, hanging on two hooks.
    hx, hy = t.hook(-0.78, 1.38)
    t.hook(-0.78 + HOLE * 2, 1.38)
    hx += HOLE
    t.shape([(-0.012, -0.3), (0.012, -0.3), (0.014, -0.05), (0.01, 0.0), (-0.01, 0.0), (-0.014, -0.05)], 0.022,
        (hx, hy - 0.004), 0.0, t.wood, axis=(0, 1, 0), proud=0.03)
    t.shape([(-0.06, 0.0), (0.045, 0.0), (0.06, 0.008), (0.06, 0.03), (0.045, 0.038), (-0.04, 0.038), (-0.075, 0.03),
        (-0.085, 0.019), (-0.075, 0.008)], 0.03, (hx, hy - 0.004), 0.0, t.steel, proud=0.026)
    # Hand saw: blade tapering to the tip, its wooden handle with the hand hole.
    sx, sy = t.hook(-0.3, 1.66, reach=0.03)
    blade = [(-0.03, 0.0), (0.42, 0.04), (0.42, 0.075), (-0.03, 0.12)]
    t.shape(blade, 0.0012, (sx - 0.1, sy - 0.111), -0.05, t.steel, proud=0.012)
    t.shape([(0.0, 0.0), (0.1, -0.01), (0.12, 0.05), (0.1, 0.13), (0.0, 0.13), (-0.02, 0.06)], 0.022,
        (sx - 0.23, sy - 0.116), -0.05, t.wood, proud=0.002)
    # Two files with wooden handles, side by side, tips down.
    for i, (fx, ln) in enumerate(((0.12, 0.26), (0.2, 0.22))):
        x, y = t.hook(fx, 1.62, reach=0.03)
        t.shape([(-0.009, -ln), (0.009, -ln), (0.011, -0.04), (0.004, -0.02), (-0.004, -0.02), (-0.011, -0.04)], 0.005,
            (x, y + 0.012), 0.0, t.steel, proud=0.012)
        t.shape(rect(0.024, 0.1), 0.022, (x, y + 0.012 - ln - 0.05), 0.0, t.wood, axis=(0, 1, 0), proud=0.004)
    # Pliers (two crossing arms), and an open spanner.
    px, py = t.hook(0.45, 1.52)
    for side in (-1, 1):
        t.shape([(-0.006, -0.18), (0.006, -0.18), (0.009, -0.03), (0.004, 0.04), (-0.004, 0.04), (-0.009, -0.03)], 0.008,
            (px, py - 0.01), side * 0.12, t.steel, proud=0.018 + (side + 1) * 0.004)
    wx, wy = t.hook(0.75, 1.6)
    t.shape([(-0.011, -0.22), (0.011, -0.22), (0.011, 0.0), (0.024, 0.015), (0.024, 0.05), (0.008, 0.04), (0.008, 0.02),
        (-0.008, 0.02), (-0.008, 0.04), (-0.024, 0.05), (-0.024, 0.015), (-0.011, 0.0)], 0.006, (wx, wy - 0.06), math.pi,
        t.steel, proud=0.02)
    # Tongs for hot work, long, on the right.
    gx, gy = t.hook(0.98, 1.82)
    for side in (-1, 1):
        t.shape([(-0.007, -0.55), (0.007, -0.55), (0.007, -0.05), (0.012, 0.0), (0.004, 0.05), (-0.004, 0.05), (-0.008, -0.05)],
            0.01, (gx, gy - 0.01), side * 0.04, t.steel, proud=0.016 + (side + 1) * 0.005)


def more_tools(t):
    # Three screwdrivers side by side, tips down, and a hacksaw lying across the lower half of the board.
    for i, ln in enumerate((0.13, 0.1, 0.08)):
        x, y = t.hook(-0.55 + i * HOLE * 2, 1.3, reach=0.025)
        t.shape(rect(0.026, 0.09), 0.026, (x, y - 0.05), 0.0, t.wood, axis=(0, 1, 0), proud=0.006)
        t.shape([(-0.0035, -ln), (0.0035, -ln), (0.0035, 0.0), (-0.0035, 0.0)], 0.007, (x, y - 0.095), 0.0, t.steel, proud=0.016)
    hx, hy = t.hook(-0.05, 1.1, reach=0.03)
    t.hook(0.25, 1.1, reach=0.03)
    frame = [(-0.2, -0.004), (0.2, -0.004), (0.2, 0.07), (0.19, 0.07), (0.19, 0.004), (-0.19, 0.004), (-0.19, 0.07), (-0.2, 0.07)]
    t.shape(frame, 0.008, (hx + 0.15, hy), 0.0, t.steel, proud=0.02)
    t.shape(rect(0.38, 0.012), 0.0008, (hx + 0.15, hy + 0.064), 0.0, t.steel, proud=0.022)
    t.shape([(0.0, 0.0), (0.07, 0.0), (0.08, 0.03), (0.07, 0.06), (0.0, 0.05)], 0.024, (hx + 0.35, hy + 0.006), 0.0, t.wood, proud=0.012)


def on_bench(t):
    # A length of round bar and a cut plate lying on the top (what the side business is made from).
    bar = K.cylinder(0.022, 0.022, 0.5, 14)
    K.bevel(bar, 0.002, 1)
    K.jitter(bar, 0.0006, 20, 3.0)
    t.steel.add(bar, K.xform((0.45, TOP + 0.022, 0.12), K.rot_y(0.3) @ K.rot_z(math.pi / 2)), seed=0.6)
    plate = K.box((0.32, 0.01, 0.2))
    K.bevel(plate, 0.0015, 1)
    K.jitter(plate, 0.0008, 15, 4.0)
    t.steel.add(plate, K.xform((0.0, TOP + 0.005, 0.12), K.rot_y(0.4)), seed=0.65)


# ------------------------------------------------------------------ vise, anvil

VISE_X, VISE_Z = -0.8, SZ / 2


def vise():
    cast = K.Part()
    st = K.Part()
    y0 = TOP
    base = K.box((0.2, 0.022, 0.16))
    K.bevel(base, 0.004, 2)
    cast.add(base, K.xform((VISE_X, y0 + 0.011, VISE_Z - 0.12)), seed=0.2)
    # Fixed jaw body with ribs, and the moving jaw at the front over the bench edge on its slide.
    body = K.box((0.16, 0.12, 0.07))
    K.bevel(body, 0.008, 2)
    cast.add(body, K.xform((VISE_X, y0 + 0.082, VISE_Z - 0.1)), seed=0.22)
    for sx in (-1, 1):
        rib = K.prism([(0.0, 0.0), (0.06, 0.0), (0.0, 0.08)], 0.012)
        K.bevel(rib, 0.002, 1)
        cast.add(rib, K.xform((VISE_X + sx * 0.05, y0 + 0.022, VISE_Z - 0.135), K.rot_y(math.pi / 2)), seed=0.23)
    slide = K.box((0.07, 0.05, 0.22))
    K.bevel(slide, 0.005, 2)
    cast.add(slide, K.xform((VISE_X, y0 + 0.05, VISE_Z - 0.02)), seed=0.24)
    mj = K.box((0.16, 0.11, 0.06))
    K.bevel(mj, 0.008, 2)
    cast.add(mj, K.xform((VISE_X, y0 + 0.087, VISE_Z + 0.04)), seed=0.25)
    for bx in (-0.075, 0.075):
        for bz in (-0.18, -0.06):
            bolt = K.cylinder(0.009, 0.009, 0.008, 6)
            st.add(bolt, K.xform((VISE_X + bx, y0 + 0.026, VISE_Z + bz)), seed=0.6)
    # Jaw plates, chequered faces facing each other.
    for z in (VISE_Z - 0.0635, VISE_Z + 0.0085):
        jp = K.box((0.15, 0.035, 0.007))
        K.bevel(jp, 0.001, 1)
        st.add(jp, K.xform((VISE_X, y0 + 0.124, z)), seed=0.62)
    spindle = K.cylinder(0.011, 0.011, 0.14, 12)
    st.add(spindle, K.xform((VISE_X, y0 + 0.05, VISE_Z + 0.12), K.rot_x(math.pi / 2)), seed=0.64)
    boss = K.cylinder(0.022, 0.024, 0.03, 16)
    K.bevel(boss, 0.003, 1)
    cast.add(boss, K.xform((VISE_X, y0 + 0.05, VISE_Z + 0.085), K.rot_x(math.pi / 2)), seed=0.26)
    bar = K.cylinder(0.0075, 0.0075, 0.26, 10)
    st.add(bar, K.xform((VISE_X, y0 + 0.05, VISE_Z + 0.185)), seed=0.66)
    for sy in (-1, 1):
        st.add(K.sphere(0.012, 12, 6), K.xform((VISE_X, y0 + 0.05 + sy * 0.13, VISE_Z + 0.185)), seed=0.66)
    cast.commit("wb_vise", 40)
    st.commit("wb_vise_steel", 40)


def anvil_and_stump():
    stump = K.Part()
    prof = [(0.0, 0.0), (STUMP_R + 0.012, 0.0), (STUMP_R + 0.006, 0.03), (STUMP_R, 0.1), (STUMP_R - 0.004, STUMP_H - 0.02),
        (STUMP_R - 0.012, STUMP_H), (0.0, STUMP_H)]

    def log(p, a, i):
        # Not round: a sawn log, a few checks (shallow grooves) running up it.
        r = math.hypot(p.x, p.z)
        if r > 1e-6:
            d = K.noise3((math.cos(a) * 2, p.y * 3, math.sin(a) * 2), 1.0, 7.0) * 0.008
            for c in (0.7, 2.6, 4.4):
                da = math.atan2(math.sin(a - c), math.cos(a - c))
                d -= 0.006 * math.exp(-(da / 0.04) ** 2)
            s = (r + d) / r
            p.x *= s
            p.z *= s
        return p

    st = K.lathe(prof, 40, deform=log, closed=False)
    stump.add(st, K.xform(tuple(STUMP)), seed=0.7, axis=(0, 1, 0))
    stump.commit("wb_stump", 40)
    anvil = K.Part()
    y = STUMP_H
    feet = K.box((0.2, 0.03, 0.13))
    K.bevel(feet, 0.008, 2)
    anvil.add(feet, K.xform(tuple(STUMP + Vector((0, y + 0.015, 0)))), seed=0.4)
    waist = K.cylinder(0.035, 0.05, 0.07, 8)
    K.bevel(waist, 0.006, 1)
    anvil.add(waist, K.xform(tuple(STUMP + Vector((0, y + 0.065, 0))), scale=(1.4, 1, 1)), seed=0.41)
    face = K.box((0.2, 0.045, 0.075))
    K.bevel(face, 0.004, 2)
    anvil.add(face, K.xform(tuple(STUMP + Vector((0.0, y + 0.122, 0)))), seed=0.42)
    # The horn: a cone off the face's end, drooping a little.
    path = [STUMP + Vector((0.1 + 0.11 * t, y + 0.125 - 0.012 * t * t, 0)) for t in [k / 8 for k in range(9)]]
    radii = [0.033 * (1 - t) ** 0.8 + 0.003 for t in [k / 8 for k in range(9)]]
    anvil.add(K.tube(path, 0.03, 14, radii=radii), seed=0.43)
    heel = K.box((0.05, 0.03, 0.06))
    K.bevel(heel, 0.004, 1)
    anvil.add(heel, K.xform(tuple(STUMP + Vector((-0.12, y + 0.13, 0)))), seed=0.44)
    # Hardy hole in the heel: a dark square (inset box), and four spikes holding it to the stump.
    for sx in (-1, 1):
        for sz in (-1, 1):
            sp = K.box((0.008, 0.03, 0.008))
            anvil.add(sp, K.xform(tuple(STUMP + Vector((sx * 0.105, y + 0.012, sz * 0.07))), K.rot_z(sx * 0.2)), seed=0.45)
    anvil.commit("wb_anvil", 40)


timber()
board()
tools = Tools()
hang_tools(tools)
more_tools(tools)
on_bench(tools)
tools.commit()
vise()
anvil_and_stump()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/weapon_bench.py)")
print("wrote", OUT)
