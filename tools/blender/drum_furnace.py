"""The drum furnace and its foot bellows (game/scripts/foundry/visuals/furnace_art.gd), modelled in Blender.

Storyboard (approved by the user, 11.12.2026): an oil drum with real sheet thickness at the cut rim, two rolled
hoops, top and bottom chimes, a welded side seam and dents; a rammed refractory lining with an uneven,
troweled lip; a dry-laid brick plinth of two courses with chipped bricks; a stovepipe flue of crimped sections
with a four-gore elbow, clamp bands and a rain cap; a lid on a hinge, standing open; the tuyere with flange and
blast gate; a foot bellows of planked boards (its deeper leather pleats are made in the game). Comparison pictures: oil drums in
Junkyard Simulator, forge and bellows in Kingdom Come: Deliverance II and Medieval Blacksmith (Steam pages).

Frame and sizes are the game's (foundry_kit: Godot frame), so the constants of furnace_art.gd hold: drum
radius 0.5, rim at 0.766, lining inside 0.405, hearth 0.12, stack at (0, -0.84) up to 2.3; bellows hinge at
(-0.27, 0.085), board 0.58 x 0.03 x 0.34. Objects (one per material of the game):

  furnace:  drum_shell (painted sheet)   drum_iron (bails, tuyere, hinge)   lining (refractory)
            bricks                       flue (stovepipe)                    lid_steel, lid_clay (origin: hinge)
  bellows:  bellows_base (wood)          bellows_iron (nozzle, hinge pin)
            bellows_top (wood; origin: hinge)   bellows_pad (rubber; origin: hinge)
The bellows' leather stays a mesh of the game (FurnaceArt._leather_mesh): it is built closed, all its rings
in one plane, so its faces have no area and no normals of their own a file could carry.

    PYTHONPATH=<bpy env> python3 tools/blender/drum_furnace.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/drum_furnace.glb"

DRUM_R = 0.5
TOP = 0.766
LINING_IN = 0.405
HEARTH = 0.12
STACK_X, STACK_Z = 0.0, -0.84
STACK_TOP = 2.3
PIPE_R = 0.066
SHEET = 0.0016
HINGE = (-0.27, 0.085)
BOARD = (0.58, 0.03, 0.34)
LID_HINGE = (-0.512, TOP + 0.012)  # (x, y), axis along z
LID_OPEN = math.radians(108.0)
SEAM_A = math.radians(120.0)

random.seed(4711)
K.reset()


# ------------------------------------------------------------------ drum

# (angle, y or None for the full height, radius in m) of the sheet kept free of dents: the maker's plate
# (furnace_art.gd, -22 deg), the seam strip, the flue collar, the bail lugs and the tuyere flange.
FLAT_PATCHES = ((math.radians(-22.0), 0.375, 0.10), (SEAM_A, None, 0.02), (math.pi, 0.6, 0.10),
    (math.pi / 2, 0.585, 0.11), (-math.pi / 2, 0.585, 0.11), (math.pi / 2, 0.195, 0.07))


def drum_dents(p, a, i):
    """Low dents in the sheet (a drum that has been rolled about and kicked); none at the chimes and hoops,
    which are stiff."""
    p = Vector(p)
    y = p.y
    stiff = min(abs(y - 0.03), abs(y - 0.25), abs(y - 0.5), abs(y - 0.745))
    if stiff < 0.025 or y < 0.0:
        return p
    fade = min(1.0, (stiff - 0.025) / 0.04)
    # Where something sits on the sheet it stays true, so nothing floats or sinks in.
    for pa, py, pr in FLAT_PATCHES:
        da = (a - pa + math.pi) % (2 * math.pi) - math.pi
        dist = math.hypot(da * DRUM_R, 0.0 if py is None else y - py)
        if dist < pr + 0.04:
            fade *= max(0.0, (dist - pr) / 0.04)
    d = K.noise3((math.sin(a) * 2.2, y * 3.0, math.cos(a) * 2.2), 1.0, 3.0) * 0.006
    # Two real knocks: one on the front (beside the maker's plate), one by the seam.
    for ka, ky, kr, depth in ((0.55, 0.40, 0.09, 0.011), (2.4, 0.62, 0.07, 0.008)):
        da = (a - ka + math.pi) % (2 * math.pi) - math.pi
        dist = math.hypot(da * DRUM_R, y - ky)
        if dist < kr:
            d -= depth * (0.5 + 0.5 * math.cos(math.pi * dist / kr))
    r = math.hypot(p.x, p.z)
    if r < 1e-6:
        return p
    s = (r + d * fade) / r
    return Vector((p.x * s, p.y, p.z * s))


def hoop(y):
    """Rolling hoop swaged out of the sheet: (radius, y) points of a smooth bead 32 mm tall, 11 mm proud."""
    pts = []
    for k in range(9):
        t = k / 8
        pts.append((DRUM_R - 0.006 + 0.017 * math.sin(math.pi * t) ** 1.4, y - 0.016 + 0.032 * t))
    return pts


def flat(y0, y1, step=0.018):
    """Plain sheet between two features, in rows close enough for the dents to bend smoothly."""
    n = max(1, round((y1 - y0) / step))
    return [(DRUM_R - 0.006, y0 + (y1 - y0) * k / n) for k in range(n + 1)]


def drum_shell():
    part = K.Part()
    t = SHEET
    outer = [(0.47, 0.0), (0.492, 0.004), (0.504, 0.014), (0.507, 0.026), (0.503, 0.038), (0.494, 0.046)]
    outer += flat(0.06, 0.234) + hoop(0.25) + flat(0.266, 0.484) + hoop(0.5) + flat(0.516, 0.712)
    # Top chime: the rolled seam of the head that was cut out, left on as a stiff rim.
    outer += [(0.499, 0.732), (0.506, 0.742), (0.507, 0.754), (0.503, TOP - 0.002),
        (0.497, TOP)]
    inner = [(r - t, y) for r, y in reversed(outer[:-1])]
    # Cut edge: the sheet shows its thickness, a little burr, then runs down inside to the lining.
    inner = [(0.4925, TOP - 0.004)] + [(r, y) for r, y in inner if y < TOP - 0.01 and y > 0.05]
    prof = outer + inner + [(0.0, 0.012)]
    prof = [(0.0, 0.0)] + prof
    part.add(K.lathe(prof, 72, drum_dents), seed=0.3)
    # The drum's side seam: a lapped strip with a weld bead down its edge.
    sd = Vector((math.sin(SEAM_A), 0, math.cos(SEAM_A)))
    for y0, y1 in ((0.05, 0.232), (0.27, 0.482), (0.52, 0.718)):
        h = y1 - y0
        strip = K.box((0.024, h, 0.0016))
        K.bevel(strip, 0.0006, 1, 60)
        part.add(strip, K.xform(sd * (DRUM_R - 0.0055) + Vector((0, (y0 + y1) / 2, 0)), K.rot_y(SEAM_A)), seed=0.2)
        n = int(h / 0.007)
        for k in range(n):
            y = y0 + (k + 0.5) * h / n
            ripple = K.sphere(0.0042, 8, 4)
            K.jitter(ripple, 0.0008, 400, k)
            side = K.rot_y(SEAM_A) @ Vector((0.012, 0, 0))
            part.add(ripple, K.xform(sd * (DRUM_R - 0.004) + side + Vector((0, y, 0)), K.rot_y(SEAM_A), (1.0, 0.55, 0.7)),
                seed=0.25)
    return part.commit("drum_shell", 40)


# ------------------------------------------------------------------ iron: bails, tuyere, lid hinge

def drum_iron():
    part = K.Part()
    for s in (-1.0, 1.0):
        # Round-bar lifting handle, drooping, its ends welded into two lugs.
        droop = Vector((s * math.cos(0.6), -math.sin(0.6), 0.0))
        path = K.arc_points((s * 0.5, 0.58, 0), (0, 0, 1), droop, 0.085, 0.0, math.pi, 14)
        part.add(K.tube(path, 0.0105, 10), seed=0.4)
        for z in (-0.085, 0.085):
            lug = K.box((0.02, 0.05, 0.035))
            K.bevel(lug, 0.004, 2)
            part.add(lug, K.xform((s * 0.502, 0.585, z)), seed=0.5)
    # Tuyere: pipe from the bellows nozzle into the drum.
    path = [(0.86, 0.125, 0), (0.79, 0.125, 0), (0.74, 0.127, 0), (0.69, 0.142, 0), (0.645, 0.172, 0), (0.6, 0.19, 0),
        (0.55, 0.195, 0)]
    part.add(K.tube(path, 0.036, 16), seed=0.1)
    # Its mouth stands a finger's breadth out of the lining into the hearth: open, a wall you can see into.
    mouth = K.lathe([(0.036, 0.0), (0.036, 0.157), (0.031, 0.157), (0.031, 0.09), (0.0, 0.09), (0.0, 0.0)], 20)
    part.add(mouth, K.xform((0.55, 0.195, 0), K.rot_z(math.pi / 2)), seed=0.1)
    flange = K.lathe([(0.034, -0.006), (0.06, -0.006), (0.061, 0.006), (0.034, 0.006)], 24)
    part.add(flange, K.xform((0.5, 0.195, 0), K.rot_z(-math.pi / 2)), seed=0.6)
    # Blast gate: a slotted plate across the pipe and its lever.
    gate = K.box((0.016, 0.1, 0.1))
    K.bevel(gate, 0.003, 2)
    part.add(gate, K.xform((0.79, 0.125, 0)), seed=0.7)
    part.add(K.tube([(0.79, 0.17, 0.0), (0.79, 0.21, 0.02), (0.79, 0.25, 0.05)], 0.0075, 8), seed=0.8)
    knob = K.sphere(0.016, 12, 6)
    part.add(knob, K.xform((0.79, 0.255, 0.053)), seed=0.9)
    # Lid hinge: two knuckles welded to the drum's chime, a pin through them.
    hx, hy = LID_HINGE
    for z in (-0.16, 0.16):
        knuckle = K.cylinder(0.011, 0.011, 0.05, 12)
        K.bevel(knuckle, 0.002, 1)
        part.add(knuckle, K.xform((hx, hy, z), K.rot_x(math.pi / 2)), seed=0.35)
        leaf = K.box((0.03, 0.04, 0.045))
        K.bevel(leaf, 0.003, 1)
        part.add(leaf, K.xform((hx + 0.008, hy - 0.025, z)), seed=0.36)
    pin = K.cylinder(0.005, 0.005, 0.37, 8)
    part.add(pin, K.xform((hx, hy, 0), K.rot_x(math.pi / 2)), seed=0.37)
    return part.commit("drum_iron", 40)


# ------------------------------------------------------------------ lining

def lining_lip(p, a, i):
    """The rammed refractory: the lip was troweled by hand, so it waves and has a few chips. Its outside stays
    clear of the drum's dents (2 cm inside the sheet), so the dents never cut through to it."""
    p = Vector(p)
    r = math.hypot(p.x, p.z)
    if p.y > 0.7 and r > 0.3:
        w = (p.y - 0.7) / 0.08
        n = K.noise3((math.sin(a) * 3.0, 0.0, math.cos(a) * 3.0), 1.0, 7.0)
        n2 = K.noise3((math.sin(a) * 11.0, 0.0, math.cos(a) * 11.0), 1.0, 8.0)
        dy = (n * 0.009 + n2 * 0.003) * w
        dr = (K.noise3((math.sin(a) * 6.0, p.y * 20, math.cos(a) * 6.0), 1.0, 9.0) * 0.004) * w
        s = (r + dr) / r
        return Vector((p.x * s, p.y + dy, p.z * s))
    if r > 0.3:
        dr = K.noise3((math.sin(a) * 4.0, p.y * 6.0, math.cos(a) * 4.0), 1.0, 10.0) * 0.003
        s = (r + dr) / r
        return Vector((p.x * s, p.y, p.z * s))
    return p


def lining():
    part = K.Part()
    prof = [(0.472, TOP - 0.012), (0.471, 0.774), (0.462, 0.781), (0.44, 0.784), (0.418, 0.778), (0.409, 0.766),
        (LINING_IN, 0.745), (LINING_IN, 0.6), (LINING_IN + 0.003, 0.45), (LINING_IN + 0.004, 0.3),
        (LINING_IN + 0.006, HEARTH + 0.035), (0.392, HEARTH + 0.012), (0.37, HEARTH + 0.004), (0.2, HEARTH + 0.001),
        (0.0, HEARTH), (0.0, 0.02), (0.472, 0.02)]
    part.add(K.lathe(prof, 64, lining_lip), seed=0.5)
    return part.commit("lining", 50)


# ------------------------------------------------------------------ bricks

def brick(chip):
    """One brick, 22 x 6.5 x 10.5 cm, rounded edges, sometimes a corner knocked off."""
    b = K.box((0.22, 0.065, 0.105))
    if chip:
        import bmesh
        corner = Vector((random.choice((-1, 1)) * 0.11, 0.0325, random.choice((-1, 1)) * 0.0525))
        n = Vector((corner.x / 0.11, 1.0, corner.z / 0.0525)).normalized()
        cut = random.uniform(0.012, 0.022)
        geom = b.verts[:] + b.edges[:] + b.faces[:]
        res = bmesh.ops.bisect_plane(b, geom=geom, plane_co=corner - n * cut, plane_no=n, clear_outer=True)
        edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.edgeloop_fill(b, edges=edges)
    K.bevel(b, 0.006, 2, 40)
    K.jitter(b, 0.0012, 25, random.random() * 10)
    return b


def bricks():
    part = K.Part()
    # Two dry-laid courses around the foot of the drum, the upper one laid over the joints.
    for course in range(2):
        count = 16
        for i in range(count):
            a = 2 * math.pi * (i + 0.5 * course + random.uniform(-0.06, 0.06)) / count
            r = 0.585 + random.uniform(-0.008, 0.012)
            y = 0.0325 + course * 0.066 + random.uniform(-0.002, 0.002)
            rot = K.rot_y(a + math.radians(random.uniform(-4, 4))) @ K.rot_z(math.radians(random.uniform(-1.5, 1.5)))
            pos = Vector((math.sin(a) * r, y, math.cos(a) * r))
            part.add(brick(random.random() < 0.35), K.xform(pos, rot), axis=(1, 0, 0))
    # A spare stack by the flue, the top one askew.
    for i in range(3):
        rot = K.rot_y(0.3 + math.radians(random.uniform(-8, 8) + (14 if i == 2 else 0)))
        part.add(brick(i == 1), K.xform((0.52, 0.0335 + i * 0.066, -0.98), rot), axis=(1, 0, 0))
    return part.commit("bricks", 40)


# ------------------------------------------------------------------ flue

def pipe_section(y0, y1, r=PIPE_R, crimp_top=True):
    """Stovepipe section along +Y: thin wall and a crimped (corrugated, narrower)
    top end that slides into the next section."""
    t = 0.0012
    prof = [(r, y0), (r, y1 - (0.045 if crimp_top else 0.0))]
    if crimp_top:
        prof += [(r - 0.004, y1 - 0.035), (r - 0.004, y1)]
    inner = [(rr - t, yy) for rr, yy in reversed(prof)]
    bm = K.lathe(prof + inner, 40, crimp if crimp_top else None)
    return bm


def crimp(p, a, i):
    """Corrugations of the crimped end (24 round the pipe)."""
    p = Vector(p)
    r = math.hypot(p.x, p.z)
    if i >= 2 and i <= 5:
        s = (r + 0.0016 * math.cos(24 * a)) / r
        return Vector((p.x * s, p.y, p.z * s))
    return p


def flue():
    part = K.Part()
    x, z = STACK_X, STACK_Z
    bend = 0.13
    # Collar on the drum and the horizontal run (a lathe about Y turned onto Z).
    horiz = K.lathe([(PIPE_R, 0.0), (PIPE_R, 0.31), (PIPE_R - 0.0012, 0.31), (PIPE_R - 0.0012, 0.0)], 40)
    part.add(horiz, K.xform((x, 0.6, -0.40), K.rot_x(-math.pi / 2)), seed=0.4)
    collar = K.lathe([(PIPE_R, -0.012), (0.095, -0.012), (0.097, 0.0), (0.095, 0.004), (PIPE_R + 0.002, 0.006)], 40)
    K.bevel(collar, 0.0015, 1)
    # The collar is bent to the drum's curve (a flat ring would gape at the sides).
    collar.transform(K.xform((x, 0.6, -0.505), K.rot_x(-math.pi / 2)))
    for v in collar.verts:
        v.co.z += DRUM_R - math.sqrt(max(DRUM_R ** 2 - v.co.x ** 2, 0.0))
    part.add(collar, seed=0.45)
    # Four-gore elbow: four mitred gores turning the pipe from -Z to +Y, a seam at each of the five joints.
    c = Vector((x, 0.6 + bend, z + bend))
    pts = []
    for k in range(5):
        ang = math.pi / 2 * k / 4
        pts.append(c + Vector((0, -math.cos(ang), -math.sin(ang))) * bend)
    gores = pts + [Vector((x, 0.6 + bend + 0.02, z))]
    part.add(K.tube(gores, PIPE_R, 40, caps=False), seed=0.42)
    for k in range(5):
        ang = math.pi / 2 * k / 4
        mid = c + Vector((0, -math.cos(ang), -math.sin(ang))) * bend
        tangent = Vector((0, math.sin(ang), -math.cos(ang)))
        seam = K.torus(PIPE_R + 0.001, 0.0022, 40, 6)
        part.add(seam, K.xform(mid, K.basis_y(tangent)), seed=0.43)
    # Vertical stack in three crimped sections.
    y = 0.6 + bend + 0.02
    for y1 in (1.15, 1.75, STACK_TOP):
        part.add(pipe_section(y - 0.03, y1, crimp_top=y1 < STACK_TOP), K.xform((x, 0, z)), seed=random.random())
        y = y1
    # Clamp bands over the joints and at the top.
    for yb in (1.15, 1.75, STACK_TOP - 0.02):
        band = K.lathe([(PIPE_R + 0.001, -0.009), (0.0715, -0.009), (0.0715, 0.009), (PIPE_R + 0.001, 0.009)], 40)
        part.add(band, K.xform((x, yb, z)), seed=0.8)
    # Damper: a spindle through the stack and a flat wing handle.
    part.add(K.cylinder(0.0045, 0.0045, 0.2, 8), K.xform((x, 1.0, z), K.rot_z(math.pi / 2)), seed=0.1)
    wing = K.box((0.012, 0.025, 0.07))
    K.bevel(wing, 0.003, 1)
    part.add(wing, K.xform((x + 0.1, 1.0, z - 0.03)), seed=0.1)
    # Rain cap: a shallow cone with a rolled rim on three bent strap legs.
    cap = K.lathe([(0.0, STACK_TOP + 0.2), (0.172, STACK_TOP + 0.118), (0.178, STACK_TOP + 0.112),
        (0.176, STACK_TOP + 0.106), (0.168, STACK_TOP + 0.11), (0.0, STACK_TOP + 0.196)], 48)
    part.add(cap, K.xform((x, 0, z)), seed=0.5)
    for i in range(3):
        a = 2 * math.pi * i / 3
        d = Vector((math.sin(a), 0, math.cos(a)))
        leg = K.tube([d * (PIPE_R + 0.003) + Vector((0, STACK_TOP - 0.03, 0)), d * (PIPE_R + 0.004) + Vector((0, STACK_TOP + 0.04, 0)),
            d * 0.1 + Vector((0, STACK_TOP + 0.1, 0)), d * 0.13 + Vector((0, STACK_TOP + 0.112, 0))], 0.004, 6)
        part.add(leg, K.xform((x, 0, z)), seed=0.5)
    return part.commit("flue", 40)


# ------------------------------------------------------------------ lid on its hinge

def lid_frame():
    """Lid pose: closed it lies on the rim; open it has turned LID_OPEN about the hinge (axis z)."""
    hx, hy = LID_HINGE
    m = K.xform((hx, hy, 0), K.rot_z(LID_OPEN)) @ K.xform((-hx, -hy, 0))
    return m


def lid():
    steel = K.Part()
    frame = lid_frame()
    y0 = TOP + 0.002
    prof = [(0.0, y0 + 0.074), (0.3, y0 + 0.074), (0.47, y0 + 0.068), (0.484, y0 + 0.055), (0.486, y0 + 0.008),
        (0.482, y0), (0.478, y0), (0.476, y0 + 0.05), (0.465, y0 + 0.062), (0.3, y0 + 0.07), (0.09, y0 + 0.07),
        (0.08, y0 + 0.062), (0.0, y0 + 0.062)]
    steel.add(K.lathe(prof, 64), frame, seed=0.35)
    # Bow handle on top, two hinge straps riveted across the lid.
    handle = K.arc_points((0, y0 + 0.074, 0), (math.cos(0.4), 0, -math.sin(0.4)), (0, 1, 0), 0.1, 0.0, math.pi, 14)
    steel.add(K.tube(handle, 0.011, 10), frame, seed=0.1)
    hx, hy = LID_HINGE
    # Straps and curls sit inside the drum's knuckles (z +-0.16) on the same pin.
    for z in (-0.10, 0.10):
        strap = K.box((0.2, 0.006, 0.04))
        K.bevel(strap, 0.002, 1)
        steel.add(strap, frame @ K.xform((hx + 0.11, y0 + 0.077, z)), seed=0.2)
        curl = K.cylinder(0.0105, 0.0105, 0.044, 12)
        steel.add(curl, frame @ K.xform((hx, hy, z), K.rot_x(math.pi / 2)), seed=0.2)
    ob_s = steel.commit("lid_steel", 40, origin=(hx, hy, 0))
    clay = K.Part()
    plug = [(0.08, y0 + 0.062), (0.082, y0 + 0.02), (0.1, y0 + 0.004), (0.42, y0 + 0.004), (0.445, y0 + 0.022),
        (0.452, y0 + 0.06), (0.476, y0 + 0.06), (0.0, y0 + 0.062)]

    def cracked(p, a, i):
        p = Vector(p)
        if p.y < y0 + 0.03:
            p.y += K.noise3((p.x * 9, 0, p.z * 9), 1.0, 4.0) * 0.004
        return p

    clay.add(K.lathe(plug[:-1] + [(0.0, y0 + 0.062)], 64, cracked), frame, seed=0.6)
    ob_c = clay.commit("lid_clay", 50, origin=(hx, hy, 0))
    return ob_s, ob_c


# ------------------------------------------------------------------ bellows (local to the bellows node)

def plank_board(part, size, center, planks, seed):
    """A board of `planks` boards side by side along z, each with eased edges and a hair of a gap."""
    sx, sy, sz = size
    w = sz / planks
    for k in range(planks):
        p = K.box((sx, sy, w - 0.0015))
        K.bevel(p, 0.0025, 2)
        K.jitter(p, 0.0005, 20, seed + k)
        part.add(p, K.xform((center[0], center[1], center[2] - sz / 2 + (k + 0.5) * w)), seed=random.random(), axis=(1, 0, 0))


def bellows_base():
    part = K.Part()
    for x in (-0.2, 0.22):
        b = K.box((0.06, 0.04, 0.42))
        K.bevel(b, 0.004, 2)
        part.add(b, K.xform((x, 0.02, 0)), axis=(0, 0, 1))
    plank_board(part, (0.66, 0.045, 0.37), (0.02, 0.0625, 0), 3, 1.0)
    return part.commit("bellows_base", 40)


def bellows_iron():
    part = K.Part()
    hx, hy = HINGE
    # Nozzle: a tapered iron cone into the tuyere.
    nozzle = K.lathe([(0.0, 0.0), (0.05, 0.0), (0.05, 0.015), (0.024, 0.1), (0.0, 0.1)], 20)
    part.add(nozzle, K.xform((-0.28, 0.125, 0), K.rot_z(math.pi / 2)), seed=0.2)
    part.add(K.cylinder(0.011, 0.011, BOARD[2] + 0.04, 12), K.xform((hx, hy + 0.004, 0), K.rot_x(math.pi / 2)), seed=0.3)
    for z in (-0.12, 0.12):
        leaf = K.box((0.07, 0.006, 0.04))
        K.bevel(leaf, 0.0015, 1)
        part.add(leaf, K.xform((hx + 0.03, hy, z)), seed=0.4)
    return part.commit("bellows_iron", 40)


def bellows_top():
    hx, hy = HINGE
    part = K.Part()
    plank_board(part, BOARD, (hx + BOARD[0] * 0.5 + 0.005, hy + BOARD[1] * 0.5, 0), 2, 3.0)
    # A cleat across the end under the foot, where the boards are held together.
    cleat = K.box((0.04, 0.018, BOARD[2] - 0.05))  # a little narrower than the leather
    K.bevel(cleat, 0.003, 2)
    part.add(cleat, K.xform((hx + BOARD[0] - 0.05, hy - 0.009, 0)), axis=(0, 0, 1))
    ob = part.commit("bellows_top", 40, origin=(hx, hy, 0))
    pad = K.Part()
    base = K.box((0.17, 0.012, 0.27))
    K.bevel(base, 0.003, 2)
    pad.add(base, K.xform((hx + 0.47, hy + BOARD[1] + 0.006, 0)), seed=0.3)
    for i in range(5):
        rib = K.box((0.014, 0.01, 0.25))
        K.bevel(rib, 0.003, 2)
        pad.add(rib, K.xform((hx + 0.405 + i * 0.032, hy + BOARD[1] + 0.016, 0)), seed=0.3)
    ob2 = pad.commit("bellows_pad", 40, origin=(hx, hy, 0))
    return ob, ob2


# ------------------------------------------------------------------ build

furnace = K.empty("furnace")
for ob in (drum_shell(), drum_iron(), lining(), bricks(), flue(), *lid()):
    ob.parent = furnace
bellows = K.empty("bellows")
for ob in (bellows_base(), bellows_iron(), *bellows_top()):
    ob.parent = bellows
K.stats()
OUT.parent.mkdir(parents=True, exist_ok=True)
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/drum_furnace.py)")
print("wrote", OUT)
