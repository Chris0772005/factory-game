"""The blower automat (game/scripts/foundry/auto/auto_art.gd, AutoArt.blower), modelled in Blender.

Storyboard (stage U21, decided by Claude on the user's standing instruction of 15.12.2026, compared with the
fans and drives in Recycling Center Simulator and the robot cells of Find the Needle): a radial fan with a real
spiral housing (volute) that widens round the wheel into a square outlet, welded side plates, an inlet ring with
a guard grille through which the backward-curved wheel is seen turning, a finned electric motor with fan cowl
and terminal box on a console, all on a skid of steel channel with levelling feet.

Frame as in the game: the node looks at the furnace (-Z), the fan axis is X at (0, 0.36, 0), the inlet faces -X,
the motor sits on +X, the outlet leaves along -Z at the top. Objects:

  blower_skid (graphite)  blower_housing (open sheet, blue paint)  blower_housing_parts (ribs, rings, welds)  blower_motor (black)  blower_steel (bolts, flange,
  guard, shaft)  blower_impeller (not "_wheel": Godot would import that as a vehicle wheel; origin on the axis; the wheel turns about its local +Y = world -X)

    PYTHONPATH=<bpy env> python3 tools/blender/blower.py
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
AXIS_Y = 0.36
HALF_W = 0.08      # half the housing width along x
R0, R1 = 0.13, 0.23  # spiral radius at the tongue and at the outlet
OUTLET_Z = -0.31
OUT_TOP = AXIS_Y + R1


INLET_R = 0.09


def _face(bm, verts, want):
    """A face whose normal points along `want` (flips the loop if needed)."""
    f = bm.faces.new(verts)
    f.normal_update()
    if f.normal.dot(Vector(want)) < 0:
        f.normal_flip()
    return f


def shell(outline, t=0.003):
    """The housing as sheet metal with an open inlet, so the wheel can be seen turning behind the guard:
    scroll band and duct (outer and inner skin), the +X plate whole, the -X plate a ring round the inlet plus
    the duct cheek. Outline points are (z, y); the loop is closed."""
    import bmesh
    bm = bmesh.new()
    c = Vector((0.0, AXIS_Y))
    n = len(outline)
    duct_c = Vector(((outline[-2][0] + 0.0) / 2, (OUT_TOP + outline[0][1]) / 2))

    def inward(z, y):
        p = Vector((z, y))
        ref = duct_c if z < -0.12 and y > outline[0][1] - 0.002 else c
        d = (ref - p)
        return p + d.normalized() * t if d.length > 1e-6 else p

    for skin, sign in ((outline, 1), ([inward(z, y) for z, y in outline], -1)):
        lo = [bm.verts.new((-HALF_W, y, z)) for z, y in skin]
        hi = [bm.verts.new((HALF_W, y, z)) for z, y in skin]
        for i in range(n):
            j = (i + 1) % n
            mid = Vector(((skin[i][0] + skin[j][0]) / 2, (skin[i][1] + skin[j][1]) / 2))
            ref = duct_c if mid.x < -0.12 and mid.y > outline[0][1] - 0.002 else c
            out = mid - ref
            # The duct mouth (between the two last outline points) stays open.
            if i == n - 2:
                continue
            _face(bm, (lo[i], lo[j], hi[j], hi[i]), (0, out.y * sign, out.x * sign))
    # +X plate, outer and inner face.
    for x, want in ((HALF_W, 1), (HALF_W - t, -1)):
        vs = [bm.verts.new((x, y, z)) for z, y in outline]
        _face(bm, vs, (want, 0, 0))
    # -X plate: a ring from the inlet circle out to the spiral, then the duct cheek.
    phis = []
    phi0 = math.radians(120)
    steps = 48
    for i in range(steps + 1):
        phis.append(phi0 + (math.pi / 2 + 2 * math.pi - phi0) * i / steps)
    for x, want in ((-HALF_W, -1), (-HALF_W + t, 1)):
        inner = [bm.verts.new((x, AXIS_Y + INLET_R * math.sin(p), INLET_R * math.cos(p))) for p in phis]
        outer = [bm.verts.new((x, AXIS_Y + spiral_r(p) * math.sin(p), spiral_r(p) * math.cos(p))) for p in phis]
        for i in range(steps):
            _face(bm, (inner[i], inner[i + 1], outer[i + 1], outer[i]), (want, 0, 0))
        cheek = [(0.0, OUT_TOP), (OUTLET_Z, OUT_TOP), (OUTLET_Z, outline[0][1]), (outline[0][0], outline[0][1]),
            (INLET_R * math.cos(phi0), AXIS_Y + INLET_R * math.sin(phi0)), (0.0, AXIS_Y + INLET_R)]
        _face(bm, [bm.verts.new((x, y, z)) for z, y in cheek], (want, 0, 0))
    # Inside of the inlet: a short collar so the cut edge has thickness.
    ring = [Vector((0.0, AXIS_Y + INLET_R * math.sin(2 * math.pi * k / 40), INLET_R * math.cos(2 * math.pi * k / 40))) for k in range(40)]
    a = [bm.verts.new((-HALF_W, p.y, p.z)) for p in ring]
    b = [bm.verts.new((-HALF_W + t, p.y, p.z)) for p in ring]
    for k in range(40):
        m = (k + 1) % 40
        mid = (ring[k] + ring[m]) / 2
        _face(bm, (a[k], a[m], b[m], b[k]), (0, -(mid.y - AXIS_Y), -mid.z))
    return bm


def spiral_r(phi):
    return R0 + (R1 - R0) * (phi - math.pi / 2) / (2 * math.pi)


def volute_outline():
    pts = []
    phi0 = math.radians(120)
    n = 56
    for i in range(n + 1):
        phi = phi0 + (math.pi / 2 + 2 * math.pi - phi0) * i / n
        r = spiral_r(phi)
        pts.append((r * math.cos(phi), AXIS_Y + r * math.sin(phi)))
    bottom = pts[0][1]
    pts.append((OUTLET_Z, pts[-1][1]))
    pts.append((OUTLET_Z, bottom))
    return pts, bottom


def to_x(m_pos=(0, 0, 0)):
    """Prism outlines are drawn as (x', y) with x' = -z and extruded along Z; rot_y(+90) sends that extrusion
    onto X and x' onto -Z."""
    return K.xform(m_pos, K.rot_y(math.pi / 2))


def build():
    random.seed(20)
    K.reset()
    outline, bottom = volute_outline()

    sheet = K.Part()
    sheet.add(shell(outline), seed=0.1)
    sheet.commit("blower_housing", 35, recalc=False)  # open sheet: windings set by hand, keep them
    house = K.Part()
    # Fillet weld along both joints between scroll band and side plates.
    for sx in (-1, 1):
        weld = [Vector((sx * HALF_W, y, z)) for (z, y) in outline[:-2]]
        house.add(K.tube(weld, 0.0035, 6, caps=False), seed=0.13)
    # Stiffening ribs across the scroll band.
    for phi in (math.radians(200), math.radians(290), math.radians(380)):
        r = spiral_r(phi) + 0.006
        rib = K.box((HALF_W * 2 + 0.03, 0.03, 0.008))
        K.bevel(rib, 0.002, 1)
        house.add(rib, K.xform((0, AXIS_Y + r * math.sin(phi), r * math.cos(phi)), K.rot_x(-(phi - math.pi / 2))), seed=0.14)
    # Inlet: a rolled ring on the -x plate.
    ring = K.lathe([(0.088, 0.0), (0.108, 0.0), (0.112, 0.006), (0.106, 0.022), (0.095, 0.026), (0.088, 0.02)], 40)
    house.add(ring, K.xform((-HALF_W - 0.004, AXIS_Y, 0), K.rot_z(math.pi / 2)), seed=0.15)
    # Motor-side bearing housing (cast) on the +x plate.
    brg = K.lathe([(0.0, 0.0), (0.07, 0.0), (0.075, 0.008), (0.06, 0.03), (0.045, 0.034), (0.0, 0.034)], 32)
    house.add(brg, K.xform((HALF_W + 0.004, AXIS_Y, 0), K.rot_z(-math.pi / 2)), seed=0.16)
    house.commit("blower_housing_parts", 35)

    steel = K.Part()
    # Outlet flange: a square frame at the duct mouth, bolted.
    h = OUT_TOP - bottom
    mid_y = (OUT_TOP + bottom) / 2
    for (w, hh, dy, dx) in ((HALF_W * 2 + 0.05, 0.022, h / 2 + 0.011, 0), (HALF_W * 2 + 0.05, 0.022, -h / 2 - 0.011, 0)):
        bar = K.box((w, hh, 0.012))
        K.bevel(bar, 0.002, 1)
        steel.add(bar, K.xform((dx, mid_y + dy, OUTLET_Z - 0.006)), seed=0.3)
    for sx in (-1, 1):
        bar = K.box((0.022, h + 0.044, 0.012))
        K.bevel(bar, 0.002, 1)
        steel.add(bar, K.xform((sx * (HALF_W + 0.014), mid_y, OUTLET_Z - 0.006)), seed=0.3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            nut = K.cylinder(0.008, 0.008, 0.008, 6)
            steel.add(nut, K.xform((sx * (HALF_W + 0.014), mid_y + sy * (h / 2 + 0.011), OUTLET_Z - 0.015), K.rot_x(math.pi / 2)), seed=0.3)
    # Bolts round the inlet ring and the side plates' rim.
    for k in range(10):
        a = 2 * math.pi * k / 10
        b = K.cylinder(0.007, 0.007, 0.006, 6)
        steel.add(b, K.xform((-HALF_W - 0.007, AXIS_Y + math.sin(a) * 0.1, math.cos(a) * 0.1), K.rot_z(math.pi / 2)), seed=0.31)
    # Guard grille over the inlet: rings and spokes of 4 mm wire.
    for rr in (0.03, 0.055, 0.08, 0.1):
        g = K.torus(rr, 0.002, 32, 6)
        steel.add(g, K.xform((-HALF_W - 0.03, AXIS_Y, 0), K.rot_z(math.pi / 2)), seed=0.32)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p0 = Vector((-HALF_W - 0.03, AXIS_Y + math.sin(a) * 0.012, math.cos(a) * 0.012))
        p1 = Vector((-HALF_W - 0.024, AXIS_Y + math.sin(a) * 0.104, math.cos(a) * 0.104))
        steel.add(K.tube([p0, p1], 0.0022, 6), seed=0.32)
    # Shaft stub between the bearing and the motor coupling.
    shaft = K.cylinder(0.018, 0.018, 0.05, 16)
    steel.add(shaft, K.xform((HALF_W + 0.055, AXIS_Y, 0), K.rot_z(math.pi / 2)), seed=0.33)
    # Skid bolts.
    for x in (-0.2, 0.2):
        for z in (-0.17, 0.17):
            nut = K.cylinder(0.011, 0.011, 0.01, 6)
            steel.add(nut, K.xform((x, 0.1, z)), seed=0.34)
    steel.commit("blower_steel", 40)

    # Motor: flange, finned body, fan cowl with slots, terminal box; on a console.
    motor = K.Part()
    mx0, mx1 = HALF_W + 0.08, 0.37
    body = K.lathe([(0.0, 0.0), (0.09, 0.0), (0.092, 0.006), (0.092, 0.014), (0.078, 0.016), (0.078, mx1 - mx0 - 0.07),
        (0.084, mx1 - mx0 - 0.066), (0.084, mx1 - mx0), (0.06, mx1 - mx0 + 0.004), (0.0, mx1 - mx0 + 0.004)], 36)
    motor.add(body, K.xform((mx0, AXIS_Y, 0), K.rot_z(-math.pi / 2)), seed=0.5)
    for k in range(18):
        a = 2 * math.pi * k / 18
        if abs(math.sin(a) - 1) < 0.05:
            continue
        fin = K.box((mx1 - mx0 - 0.1, 0.016, 0.004))
        motor.add(fin, K.xform((mx0 + (mx1 - mx0 - 0.1) / 2 + 0.03, AXIS_Y + math.sin(a) * 0.086, math.cos(a) * 0.086), K.rot_x(math.pi / 2 - a)), seed=0.5)
    # Cowl slots: dark recesses as thin ribs on the end face.
    for k in range(-3, 4):
        slot = K.box((0.004, 0.008, 0.09 - abs(k) * 0.016))
        motor.add(slot, K.xform((mx1 + 0.005, AXIS_Y + k * 0.018, 0)), seed=0.5)
    tb = K.box((0.1, 0.06, 0.09))
    K.bevel(tb, 0.008, 2)
    motor.add(tb, K.xform((mx0 + 0.11, AXIS_Y + 0.1, 0)), seed=0.52)
    lid = K.box((0.104, 0.008, 0.094))
    K.bevel(lid, 0.003, 1)
    motor.add(lid, K.xform((mx0 + 0.11, AXIS_Y + 0.134, 0)), seed=0.52)
    gland = K.cylinder(0.012, 0.012, 0.03, 12)
    motor.add(gland, K.xform((mx0 + 0.11, AXIS_Y + 0.1, -0.055), K.rot_x(math.pi / 2)), seed=0.52)
    # Feet of the motor on the console.
    for x in (mx0 + 0.04, mx1 - 0.06):
        foot = K.box((0.03, 0.07, 0.16))
        K.bevel(foot, 0.004, 1)
        motor.add(foot, K.xform((x, AXIS_Y - 0.1, 0)), seed=0.53)
    motor.commit("blower_motor", 35)

    skid = K.Part()
    # Two channels along z, two across, a console under the motor and one under the housing.
    for x in (-0.2, 0.2):
        for part, (sz, at) in enumerate((((0.06, 0.008, 0.5), (x, 0.096)), ((0.06, 0.008, 0.5), (x, 0.044)), ((0.008, 0.06, 0.5), (x - 0.026, 0.07)))):
            b = K.box(sz)
            K.bevel(b, 0.002, 1)
            skid.add(b, K.xform((at[0], at[1], 0)), seed=0.6)
    for z in (-0.21, 0.21):
        b = K.box((0.46, 0.05, 0.05))
        K.bevel(b, 0.004, 1)
        skid.add(b, K.xform((0, 0.075, z)), seed=0.61)
    console = K.box((mx1 - mx0 + 0.02, AXIS_Y - 0.135 - 0.1, 0.2))
    K.bevel(console, 0.006, 2)
    skid.add(console, K.xform(((mx0 + mx1) / 2, (AXIS_Y - 0.135 + 0.1) / 2, 0)), seed=0.62)
    pedestal = K.box((HALF_W * 2 + 0.04, AXIS_Y - R0 - 0.1 + 0.02, 0.26))
    K.bevel(pedestal, 0.006, 2)
    skid.add(pedestal, K.xform((0, (AXIS_Y - R0 + 0.1) / 2, 0)), seed=0.63)
    for x in (-0.2, 0.2):
        for z in (-0.17, 0.17):
            f = K.lathe([(0.0, 0.0), (0.03, 0.0), (0.03, 0.01), (0.008, 0.014), (0.008, 0.04), (0.0, 0.04)], 16)
            skid.add(f, K.xform((x, 0.0, z)), seed=0.64)
    skid.commit("blower_skid", 35)

    # Wheel: back plate, shroud ring, 12 backward-curved blades, hub. Axis +Y, inlet side at +Y.
    wheel = K.Part()
    back = K.lathe([(0.0, -0.064), (0.118, -0.064), (0.118, -0.06), (0.0, -0.06)], 40)
    wheel.add(back, seed=0.7)
    shroud = K.lathe([(0.075, -0.004), (0.118, -0.012), (0.118, -0.008), (0.075, 0.0)], 40)
    wheel.add(shroud, seed=0.7)
    hub = K.lathe([(0.0, -0.075), (0.03, -0.075), (0.03, -0.05), (0.022, -0.04), (0.0, -0.04)], 20)
    wheel.add(hub, seed=0.71)
    for k in range(12):
        a0 = 2 * math.pi * k / 12
        pts = []
        for i in range(6):
            t = i / 5
            r = 0.05 + 0.066 * t
            a = a0 - 0.55 * t
            pts.append((math.sin(a) * r, math.cos(a) * r))
        # A thin curved blade between back plate and shroud.
        outline = [(x - 0.0015 * math.cos(math.atan2(x, z)), z) for x, z in pts] + [(x + 0.0015 * math.cos(math.atan2(x, z)), z) for x, z in pts[::-1]]
        blade = K.prism([(x, z) for x, z in outline], 0.052)
        wheel.add(blade, K.xform((0, -0.034, 0), K.rot_x(math.pi / 2)), seed=0.72)
    wheel.commit("blower_impeller", 40)

    K.stats()
    K.export_glb(OUT / "blower.glb", "Molten Mates, made in Blender (tools/blender/blower.py)")


if __name__ == "__main__":
    build()
