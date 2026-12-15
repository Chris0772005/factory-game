"""The sledgehammer (game/scripts/foundry/visuals/hammer_art.gd), modelled in Blender.

Storyboard (approved by the user, 15.12.2026): a forged head with its scale, polished, slightly mushroomed
striking faces and chamfers; a hickory handle with a wedge in the eye, worn lacquer and tape at the grip
(Junkyard Simulator's sledgehammer and Medieval Blacksmith's hammer as the comparison).

Sizes are those of HammerArt (head centre at y 0.755, 0.26 long, 0.062 across the flats' corners; the handle
stands on its end at the origin, head up; the hands hold it at 0.08 and 0.23). Objects:

  hammer_handle (hickory, oval, swelling to the head, knob at the end)  hammer_tape (two wraps at the grip)
  hammer_head (octagonal head with chamfers, mushroomed faces, steel wedge across the eye)

    PYTHONPATH=<bpy env> python3 tools/blender/sledge_hammer.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/sledge_hammer.glb"

HEAD_Y = 0.755
HEAD_LEN = 0.26
HEAD_R = 0.062
OVAL = 1.22  # the handle is deeper front to back (z) than across

random.seed(77)
K.reset()


def handle_radius(y):
    """Radius across (x) of the handle at height y: knob, a slim waist, swelling into the eye."""
    ys = [0.0, 0.006, 0.016, 0.03, 0.12, 0.4, 0.62, HEAD_Y - 0.03, HEAD_Y + HEAD_R + 0.004]
    rs = [0.019, 0.0275, 0.0305, 0.028, 0.0235, 0.0205, 0.0235, 0.0262, 0.0255]
    for i in range(len(ys) - 1):
        if y <= ys[i + 1]:
            t = (y - ys[i]) / (ys[i + 1] - ys[i])
            t = t * t * (3 - 2 * t)
            return rs[i] + (rs[i + 1] - rs[i]) * t
    return rs[-1]


def handle():
    part = K.Part()
    top = HEAD_Y + HEAD_R + 0.004
    prof = [(0.0, 0.0)]
    n = 60
    for i in range(n + 1):
        y = 0.002 + (top - 0.004) * i / n
        prof.append((handle_radius(y), y))
    prof.append((handle_radius(top) - 0.004, top))
    prof.append((0.0, top))

    def oval(p, a, i):
        p.z *= OVAL
        return p

    h = K.lathe(prof, 20, deform=oval, closed=False)
    K.jitter(h, 0.0003, 40, 1.0)
    part.add(h, seed=0.31, axis=(0, 1, 0))
    part.commit("hammer_handle", 40)


def tape():
    """Cloth tape wound at the grip: overlapping turns (each a slight ridge), a frayed end; two wraps where
    the hands go, the lacquer worn off between them."""
    part = K.Part()
    for y0, y1, seed in ((0.03, 0.15, 0.1), (0.19, 0.28, 0.4)):
        prof = []
        steps = 40
        for i in range(steps + 1):
            y = y0 + (y1 - y0) * i / steps
            prof.append((handle_radius(y) + 0.0011, y))
        pitch = 0.016  # tape width per turn

        def wind(p, a, i, y0=y0, pitch=pitch):
            # A ridge where each turn overlaps the one before (a helix), thinner towards the ends.
            phase = ((p.y - y0) / pitch - a / (2 * math.pi)) % 1.0
            ridge = 0.00045 if phase > 0.88 else 0.0
            s = 1.0 + ridge / max(math.hypot(p.x, p.z), 1e-6)
            p.x *= s
            p.z *= s * OVAL
            return p

        t = K.lathe(prof, 28, deform=wind, closed=False)
        K.jitter(t, 0.00015, 120, seed)
        part.add(t, seed=seed, axis=(0, 1, 0))
    part.commit("hammer_tape", 30)


def head():
    part = K.Part()
    half = HEAD_LEN / 2
    r = HEAD_R

    def prof():
        # Along the head's axis: striking face (slightly domed), the mushroomed lip, a chamfer, the body.
        return [(0.0, -half), (r - 0.02, -half + 0.0008), (r - 0.012, -half + 0.0025), (r - 0.003, -half + 0.008),
            (r + 0.0025, -half + 0.013), (r + 0.001, -half + 0.019), (r - 0.002, -half + 0.03), (r, -half + 0.05),
            (r, half - 0.05), (r - 0.002, half - 0.03), (r + 0.001, half - 0.019), (r + 0.0025, half - 0.013),
            (r - 0.003, half - 0.008), (r - 0.012, half - 0.0025), (r - 0.02, half - 0.0008), (0.0, half)]

    def forged(p, a, i):
        # Forged, not machined: the flats are not quite flat, the lip is uneven round the face.
        rough = K.noise3((p.x * 40, p.y * 40, p.z * 40), 1.0, 3.0) * 0.0008
        lip = K.noise3((a * 3, 1.0 if p.y > 0 else 0.0, 0), 1.0, 5.0) * 0.0015 if abs(p.y) > half - 0.02 else 0.0
        s = 1.0 + (rough + lip) / max(math.hypot(p.x, p.z), 1e-6)
        p.x *= s
        p.z *= s
        return p

    # Eight flats; the long corners between them chamfered (bevel), as a smith leaves them.
    hd = K.lathe(prof(), 8, deform=forged, closed=False)
    K.bevel(hd, 0.0045, 1, 40)
    # Lathe is about +Y; the head lies along X, its flats facing up and to the sides.
    part.add(hd, K.xform((0, HEAD_Y, 0), K.rot_z(math.pi / 2) @ K.rot_y(math.pi / 8)), seed=0.6)
    # The handle's end and the steel wedge driven across it, proud of the head's top.
    wedge = K.prism([(-0.004, 0.0), (0.004, 0.0), (0.0022, 0.011), (-0.0022, 0.011)], 0.044)
    K.bevel(wedge, 0.0008, 1)
    part.add(wedge, K.xform((0, HEAD_Y + r - 0.004, 0)), seed=0.62)
    part.commit("hammer_head", 35)


handle()
tape()
head()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/sledge_hammer.py)")
print("wrote", OUT)
