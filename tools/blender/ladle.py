"""The iron hall's teeming ladle (game/scripts/foundry/iron/ladle.gd), the parts that were boxes, tubes and a
torus: modelled in Blender. The shell and its lining stay lathes in the game (the pouring lip is bent there, and
MachineDetail puts its rivets on those radii).

Storyboard (stage U25, decided by Claude on the user's standing instruction of 15.12.2026; a geared teeming
ladle as small iron foundries hung them on the crane, compared with the ladles of Blacksmith Master and Forge
Industry): the bail is forged flat bar, bent in one piece from bearing to bearing, with a yoke of two cheek
plates at the top and a pin the crane hook runs under; each trunnion is a cast pin on a flange, bolted to the
pad on the shell, with a collar against the bearing; the tilting gear is a cast worm gearbox with a round
body, a flanged cover and a boss for the worm, which the shaft to the handwheel enters; the handwheel is cast,
with an oval rim, six curved spokes and a dished hub.

Frame as in the game (Ladle local): y up from the ladle's base, the lip on +Z, the gearbox on +X, the handwheel
back on -Z. Objects:

  ladle_bail (ladle frame: bail, yoke, pin, bearings), ladle_gearbox (ladle frame), ladle_trunnions (pivot
  frame: y = 0 is the tilt axis, they tip with the shell), ladle_handwheel (wheel frame: plane XY, axis Z)

    PYTHONPATH=<bpy env> python3 tools/blender/ladle.py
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
RADIUS = 0.5        # Ladle.RADIUS
PIVOT = 0.55        # Ladle.PIVOT
HANG = 1.45         # Ladle.HANG: the hook's eye
W = RADIUS + 0.2    # the bail's arms
YOKE = 1.25         # the bail's top bar: over the lip as it tips (rim up to 1.19), under the hook's ring (1.30..1.48)
PIN_Y = 1.365       # the pin rests in the hook ring's bottom
WHEEL_X = RADIUS + 0.24


def flat_bar(path, width, thick, corner=0.004):
    """A bar of `thick` x `width` swept along a polyline in the XY plane, its width along Z."""
    import bmesh
    bm = bmesh.new()
    path = [Vector((p[0], p[1], 0.0)) for p in path]
    n = len(path)
    rings = []
    hw, ht = width / 2, thick / 2
    sec = [(-ht + corner, -hw), (ht - corner, -hw), (ht, -hw + corner), (ht, hw - corner), (ht - corner, hw),
        (-ht + corner, hw), (-ht, hw - corner), (-ht, -hw + corner)]
    for i in range(n):
        t = Vector((0, 0, 0))
        if i < n - 1:
            t += (path[i + 1] - path[i]).normalized()
        if i > 0:
            t += (path[i] - path[i - 1]).normalized()
        t.normalize()
        nrm = Vector((-t.y, t.x, 0.0))
        rings.append([bm.verts.new(path[i] + nrm * a + Vector((0, 0, b))) for a, b in sec])
    k = len(sec)
    for a, b in zip(rings, rings[1:]):
        for j in range(k):
            j1 = (j + 1) % k
            bm.faces.new((a[j], a[j1], b[j1], b[j]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    return bm


def fillet(points, radius, steps=6):
    """A polyline with its inner corners rounded (as the smith bends the bar)."""
    pts = [Vector(p) for p in points]
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        d0, d1 = (a - b).normalized(), (c - b).normalized()
        ang = d0.angle(d1)
        cut = min(radius / math.tan(ang / 2), (a - b).length * 0.45, (c - b).length * 0.45)
        p0, p1 = b + d0 * cut, b + d1 * cut
        for s in range(steps + 1):
            t = s / steps
            # Quadratic Bezier through the corner: close to a circular bend at these angles.
            out.append(p0 * (1 - t) ** 2 + b * 2 * t * (1 - t) + p1 * t * t)
    out.append(pts[-1])
    return out


def build():
    random.seed(26)
    K.reset()

    # ---- bail: flat bar 90 x 35 from bearing to bearing, the yoke cheeks and the pin.
    bl = K.Part()
    path = fillet([(-W, PIVOT + 0.1), (-W, 0.95), (-0.3, YOKE), (0.3, YOKE), (W, 0.95), (W, PIVOT + 0.1)], 0.16, 8)
    bar = flat_bar(path, 0.09, 0.035)
    K.jitter(bar, 0.0015, 4.0, 0.3)
    bl.add(bar, seed=0.1, axis=(1, 0, 0))
    for s in (-1, 1):
        # Bearing eye forged on the arm's end: the trunnion pin runs in it.
        eye = K.lathe([(0.062, -0.035), (0.1, -0.035), (0.11, -0.025), (0.11, 0.025), (0.1, 0.035), (0.062, 0.035)], 28)
        bl.add(eye, K.xform((s * W, PIVOT, 0), K.rot_z(math.pi / 2)), seed=0.12)
        # Yoke cheeks: plates either side of the hook ring, riveted to the top bar.
        ch = K.prism([(-0.09, -0.04), (0.09, -0.04), (0.09, 0.08), (0.06, 0.16), (-0.06, 0.16), (-0.09, 0.08)], 0.02)
        K.bevel(ch, 0.003, 1, 30)
        bl.add(ch, K.xform((0, YOKE + 0.02, s * 0.055)), seed=0.13)
        head = K.cylinder(0.04, 0.04, 0.012, 16)
        K.bevel(head, 0.003, 1, 30)
        bl.add(head, K.xform((0, PIN_Y, s * 0.071), K.rot_x(math.pi / 2)), seed=0.14)
    pin = K.cylinder(0.024, 0.024, 0.15, 16)
    bl.add(pin, K.xform((0, PIN_Y, 0), K.rot_x(math.pi / 2)), seed=0.14)
    bl.commit("ladle_bail", 35)

    # ---- gearbox on the +X arm: round cast body, flanged cover, the worm's boss towards the handwheel.
    gb = K.Part()
    body = K.lathe([(0.0, -0.0), (0.12, 0.0), (0.135, 0.012), (0.135, 0.128), (0.125, 0.14), (0.0, 0.14)], 32)
    K.jitter(body, 0.001, 12.0, 0.4)
    gb.add(body, K.xform((W - 0.035, PIVOT, 0), K.rot_z(-math.pi / 2)), seed=0.2)
    hx, hz, rr = 0.12, 0.15, 0.035
    out = []
    for cx, cz, a0 in ((hx - rr, hz - rr, 0), (-hx + rr, hz - rr, 90), (-hx + rr, -hz + rr, 180), (hx - rr, -hz + rr, 270)):
        for k in range(5):
            a = math.radians(a0 + 90 * k / 4)
            out.append((cx + math.cos(a) * rr, cz + math.sin(a) * rr))
    fl = K.prism(out, 0.016)
    K.bevel(fl, 0.003, 1, 30)
    # Outline: first coordinate becomes -z, second stays y; the depth turns onto x.
    gb.add(fl, K.xform((W + 0.113, PIVOT, 0), K.rot_y(math.pi / 2)), seed=0.21)
    boss = K.lathe([(0.0, -0.2), (0.058, -0.2), (0.062, -0.19), (0.062, -0.175), (0.05, -0.17), (0.05, 0.08), (0.0, 0.08)], 24)
    gb.add(boss, K.xform((WHEEL_X, PIVOT, 0), K.rot_x(math.pi / 2)), seed=0.22)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        rib, m = K.box((0.12, 0.012, 0.03)), K.xform((W + 0.04, PIVOT + math.sin(a) * 0.14, math.cos(a) * 0.14), K.rot_x(-a))
        K.bevel(rib, 0.003, 1)
        gb.add(rib, m, seed=0.23)
    gb.commit("ladle_gearbox", 35)

    # ---- trunnions (pivot frame): flange bolted to the pad, neck, collar, pin into the bearing.
    tr = K.Part()
    for s in (-1, 1):
        t = K.lathe([(0.0, 0.513), (0.1, 0.513), (0.1, 0.533), (0.08, 0.54), (0.072, 0.56), (0.072, 0.61), (0.088, 0.612),
            (0.088, 0.64), (0.06, 0.645), (0.06, 0.735), (0.05, 0.745), (0.0, 0.745)], 28)
        tr.add(t, K.xform((0, 0, 0), K.rot_z(-math.pi / 2) if s > 0 else K.rot_z(math.pi / 2)), seed=0.3)
    tr.commit("ladle_trunnions", 35)

    # ---- handwheel (wheel frame): oval rim, six curved spokes, dished hub.
    hw = K.Part()
    rim = K.torus(0.2175, 0.017, 48, 10, squash=0.75)
    hw.add(rim, K.xform((0, 0, 0), K.rot_x(math.pi / 2)), seed=0.4)
    for k in range(6):
        a0 = k * math.pi / 3
        pts, radii = [], []
        for i in range(7):
            t = i / 6
            r = 0.035 + (0.205 - 0.035) * t
            a = a0 + 0.28 * math.sin(math.pi * t)
            pts.append((math.cos(a) * r, math.sin(a) * r, 0.03 * (1 - t) ** 1.5))
            radii.append(0.013 - 0.004 * t)
        hw.add(K.tube(pts, 0.012, 8, radii=radii), seed=0.41)
    hub = K.lathe([(0.0, -0.01), (0.038, -0.01), (0.042, -0.004), (0.042, 0.05), (0.036, 0.058), (0.0, 0.058)], 20)
    hw.add(hub, K.xform((0, 0, 0), K.rot_x(math.pi / 2)), seed=0.42)
    hw.commit("ladle_handwheel", 35)

    K.stats()
    K.export_glb(OUT / "ladle.glb", "Molten Mates, made in Blender (tools/blender/ladle.py)")


if __name__ == "__main__":
    build()
