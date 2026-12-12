"""The carryable crucible (game/scripts/foundry/visuals/crucible_art.gd), modelled in Blender.

Storyboard (approved by the user, 11.12.2026): a clay-graphite pot with real wall thickness, a pulled pouring
spout, a base ring and a few knocks in the rim, glaze that has run down the outside in drips; a forged shank
band with two forked lugs, the thermometer housing; two handles on hinge pins in the forks (round bar with an
eye round the pin, an iron ferrule, a turned wooden grip). Carried level, the handles are the trunnions the
pot tips about.

Sizes are those of crucible_art.gd (INNER, BAND_Y, LUG_X, HANDLE_LEN), so the melt and the hands stay where the
game puts them; the outer profile and the spout live only here now. Objects:

  crucible_shell (clay-graphite)   crucible_glaze (collar and drips)   crucible_shank (steel band, lugs, pins, thermometer housing)
  handle_iron, handle_grip         one handle, local to its hinge (origin), pointing along +x

    PYTHONPATH=<bpy env> python3 tools/blender/crucible.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/crucible.glb"

# Outside of the pot, then rim, then the inside (radius, y); INSIDE matches crucible_art.gd INNER from y 0.1 up.
OUTER = [(0.0, 0.0), (0.12, 0.0), (0.138, 0.003), (0.15, 0.011), (0.156, 0.022), (0.158, 0.03), (0.164, 0.06),
    (0.172, 0.095), (0.18, 0.13), (0.19, 0.175), (0.198, 0.22), (0.205, 0.27), (0.211, 0.32), (0.218, 0.38)]
RIM = [(0.224, 0.388), (0.23, 0.396), (0.233, 0.405), (0.233, 0.414), (0.229, 0.424), (0.219, 0.431), (0.2, 0.432),
    (0.193, 0.426)]
INSIDE = [(0.19, 0.415), (0.187, 0.33), (0.18, 0.26), (0.171, 0.2), (0.161, 0.145), (0.15, 0.1), (0.135, 0.072),
    (0.12, 0.057), (0.06, 0.053), (0.0, 0.052)]
BAND_Y = 0.255
LUG_X = 0.24
HANDLE_LEN = 0.23
SPOUT = 0.055

random.seed(1848)
K.reset()


def outer_radius(y):
    for (r0, y0), (r1, y1) in zip(OUTER[1:], OUTER[2:]):
        if y0 <= y <= y1:
            return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
    return OUTER[-1][0]


def spout(p, a):
    """Rim pulled out into a spout towards +z."""
    w = min(1.0, max(0.0, (p.y - 0.33) / 0.1))
    w = w * w * (3 - 2 * w)
    g = max(math.cos(a), 0.0) ** 8
    k = w * g
    return p + Vector((math.sin(a), 0, math.cos(a))) * SPOUT * k + Vector((0, 0.012 * k, 0))


def wobble(a, y):
    """How far the hand-made pot is out of round at angle a, height y (m, +-2.5 mm)."""
    return K.noise3((math.sin(a) * 1.6, y * 4.0, math.cos(a) * 1.6), 1.0, 2.0) * 0.0025


def surface_radius(a, y):
    """Outside of the pot as built (before the spout), so the glaze lies on it."""
    return outer_radius(y) + wobble(a, y)


def shell_shape(p, a, i):
    """Spout, a pot that is not quite round (pressed by hand, fired, used), and two knocks in the rim."""
    p = Vector(p)
    r = math.hypot(p.x, p.z)
    if r > 1e-6:
        d = wobble(a, p.y)
        if p.y > 0.395:
            for ka, kw, kd in ((2.2, 0.16, 0.006), (-1.9, 0.11, 0.004)):
                da = (a - ka + math.pi) % (2 * math.pi) - math.pi
                if abs(da) < kw:
                    p.y -= kd * (0.5 + 0.5 * math.cos(math.pi * da / kw)) * min(1.0, (p.y - 0.395) / 0.02)
        s = (r + d) / r
        p = Vector((p.x * s, p.y, p.z * s))
    return spout(p, a)


def shell():
    part = K.Part()
    part.add(K.lathe(OUTER + RIM + INSIDE, 72, shell_shape), seed=0.4)
    return part.commit("crucible_shell", 50)


def glaze():
    """Glaze that ran down the outside in the kiln: a thin collar under the rim with a ragged lower edge, and
    drips of different length and width running out of it, each ending in a bead. Its own object, so the
    game can give it the glaze's colour and sheen."""
    part = K.Part()
    t = 0.0012

    def ragged(p, a, i):
        p = Vector(p)
        if i in (0, 1):  # lower edge
            p.y -= (0.5 + 0.5 * K.noise3((math.sin(a) * 5, 0, math.cos(a) * 5), 1.0, 3.0)) * 0.012
        r = math.hypot(p.x, p.z)
        want = surface_radius(a, p.y) + (t if i in (1, 2) else 0.0002)
        s = want / r
        return spout(Vector((p.x * s, p.y, p.z * s)), a)

    collar = K.lathe([(0.21, 0.362), (0.21, 0.362), (0.22, 0.384), (0.22, 0.384)], 72, ragged)
    part.add(collar, seed=0.4)
    n = 0
    while n < 20:
        a = random.uniform(-math.pi, math.pi)
        if math.cos(a) > 0.75:
            continue  # not over the spout
        n += 1
        length = random.uniform(0.02, 0.07) if n % 3 else random.uniform(0.09, 0.17)
        width = random.uniform(0.0035, 0.0065)
        y0 = 0.374
        pts, radii = [], []
        steps = 10
        for k in range(steps + 1):
            tt = k / steps
            y = y0 - length * tt
            wob = K.noise3((a * 3, y * 25, 0), 1.0, n) * 0.02 * tt
            aa = a + wob
            r = surface_radius(aa, y) + 0.0004
            pts.append(Vector((math.sin(aa) * r, y, math.cos(aa) * r)))
            # Thick at the collar, thinning, then a bead where it stopped.
            radii.append(width * (1.15 - 0.45 * tt) + (width * 0.7 if k >= steps - 1 else 0.0))
        drip = K.tube(pts, width, 10, radii=radii)
        # Lies flat on the pot: squash along the surface normal to a third of its width.
        for v in drip.verts:
            nrm = Vector((v.co.x, 0, v.co.z)).normalized()
            radial = Vector((v.co.x, 0, v.co.z)).length
            r = surface_radius(math.atan2(v.co.x, v.co.z), v.co.y)
            v.co = v.co - nrm * (radial - r) * 0.85
        part.add(drip, seed=0.42)
    return part.commit("crucible_glaze", 60)


def shank():
    part = K.Part()
    # Forged band: flat steel with eased edges, hot-shrunk onto the pot.
    band = K.lathe([(0.203, BAND_Y - 0.02), (0.209, BAND_Y - 0.019), (0.212, BAND_Y - 0.015), (0.212, BAND_Y + 0.015),
        (0.209, BAND_Y + 0.019), (0.203, BAND_Y + 0.02)], 72)
    part.add(band, seed=0.3)
    for s in (-1.0, 1.0):
        # Forked lug riveted to the band; the handle's eye turns on a pin between its cheeks.
        foot = K.box((0.012, 0.06, 0.05))
        K.bevel(foot, 0.003, 2)
        part.add(foot, K.xform((s * 0.216, BAND_Y, 0)), seed=0.5)
        for z in (-0.0155, 0.0155):
            cheek = K.box((0.05, 0.034, 0.007))
            K.bevel(cheek, 0.0025, 2)
            part.add(cheek, K.xform((s * 0.237, BAND_Y, z)), seed=0.5)
        for y in (BAND_Y - 0.021, BAND_Y + 0.021):
            part.add(K.sphere(0.0055, 10, 5), K.xform((s * 0.222, y, 0.0), None, (0.45, 1, 1)), seed=0.6)
        pin = K.cylinder(0.0055, 0.0055, 0.046, 12)
        part.add(pin, K.xform((s * LUG_X, BAND_Y, 0), K.rot_x(math.pi / 2)), seed=0.7)
        for z in (-0.022, 0.022):
            part.add(K.sphere(0.0085, 12, 5), K.xform((s * LUG_X, BAND_Y, z), None, (1, 1, 0.45)), seed=0.7)
    # Thermometer housing on the back: bracket, then a bezel round the dial (the dial is the game's).
    bracket = K.box((0.03, 0.04, 0.03))
    K.bevel(bracket, 0.004, 2)
    part.add(bracket, K.xform((0, BAND_Y + 0.01, -0.222)), seed=0.2)
    bezel = K.lathe([(0.0, -0.012), (0.034, -0.012), (0.036, -0.008), (0.036, 0.008), (0.033, 0.011),
        (0.029, 0.011), (0.029, 0.004), (0.0, 0.004)], 32)
    part.add(bezel, K.xform((0, BAND_Y + 0.045, -0.244), K.rot_x(-math.pi / 2)), seed=0.2)
    return part.commit("crucible_shank", 40)


def handle():
    """One handle along +x from its hinge: an eye round the trunnion pin, the bent bar, a ferrule, the grip."""
    iron = K.Part()
    eye = K.torus(0.0105, 0.0045, 20, 8)
    iron.add(eye, K.xform((0, 0, 0), K.rot_x(math.pi / 2)), seed=0.3)
    bar = K.tube([(0.012, 0, 0), (0.05, 0, 0), (0.08, 0.004, 0), (0.1, 0.004, 0)], 0.0085, 10)
    iron.add(bar, seed=0.3)
    ferrule = K.lathe([(0.0, 0.0), (0.0165, 0.0), (0.018, 0.003), (0.018, 0.019), (0.0165, 0.022), (0.0, 0.022)], 20)
    iron.add(ferrule, K.xform((0.088, 0.004, 0), K.rot_z(-math.pi / 2)), seed=0.3)
    iron.commit("handle_iron", 40)
    wood = K.Part()
    # A turned grip: swelling in the middle, a bead at the end.
    prof = [(0.0, 0.0), (0.0145, 0.0), (0.017, 0.012), (0.0205, 0.05), (0.0215, 0.08), (0.0205, 0.11),
        (0.0175, 0.124), (0.0185, 0.13), (0.0175, 0.136), (0.012, 0.14), (0.0, 0.141)]
    k = (HANDLE_LEN - 0.106) / 0.141
    grip = K.lathe([(r, y * k) for r, y in prof], 24)
    K.jitter(grip, 0.0004, 60, 1.0)
    wood.add(grip, K.xform((0.106, 0.004, 0), K.rot_z(-math.pi / 2)), axis=(0, 1, 0))
    wood.commit("handle_grip", 40)


shell()
glaze()
shank()
handle()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/crucible.py)")
print("wrote", OUT)
