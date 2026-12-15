"""The sealed scrapyard crate and the pallet they are delivered on (game/scripts/foundry/stations/
sealed_crate.gd, crate_delivery.gd), modelled in Blender: two files.

Storyboard (approved by the user, 15.12.2026): a pallet with blocks and nails; crates of rough laths with
nails, a steel strap, a lead seal and a freight tag; the top crate jumps a little when one is bought
(Junkyard Simulator's crates as the comparison).

Sizes are those of the stations (crate SIZE 0.42 x 0.36 x 0.42, standing on its floor at y 0; the pallet
1.14 square, 0.144 high, as StationKit.pallet built it). Objects:

  sealed_crate.glb: crate_boards  crate_iron (strap, buckle, nail heads)  crate_seal (lead seal and wire)
                    crate_tag (freight tag, paper)
  pallet.glb:       pallet_wood  pallet_nails

    PYTHONPATH=<bpy env> python3 tools/blender/sealed_crate.py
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

CX, CY, CZ = 0.42, 0.36, 0.42
T = 0.016  # lath thickness
POST = 0.032


def crate():
    random.seed(5)
    K.reset()
    boards = K.Part()
    iron = K.Part()
    hx, hz = CX / 2, CZ / 2
    # Corner posts inside, the laths nailed on them from outside.
    for sx in (-1, 1):
        for sz in (-1, 1):
            p = K.plank((CY - 2 * T, POST, POST), seed=sx * 2 + sz, warp=0.0005, rough=0.0006)
            boards.add(p, K.xform((sx * (hx - T - POST / 2), CY / 2, sz * (hz - T - POST / 2)), K.rot_z(math.pi / 2)),
                seed=random.random(), axis=(1, 0, 0))
    rows = 3
    gap = 0.012
    bh = (CY - (rows - 1) * gap) / rows
    for face in range(4):
        rot = K.rot_y(face * math.pi / 2)
        # Faces 0 and 2 (front, back) run the full width; 1 and 3 fit between them.
        ln = CX if face % 2 == 0 else CZ - 2 * T
        for r in range(rows):
            y = bh / 2 + r * (bh + gap) + random.uniform(-0.002, 0.002)
            b = K.plank((ln + random.uniform(-0.003, 0.003), T, bh - random.uniform(0, 0.006)), seed=face * 7 + r,
                warp=0.0015, rough=0.0008, split_ends=0.002)
            m = K.xform(rot @ Vector((0, y, hz - T / 2)), rot @ K.rot_x(math.pi / 2) @ K.rot_y(math.radians(random.uniform(-0.6, 0.6))))
            boards.add(b, m, seed=random.random(), axis=(1, 0, 0))
            for ex in (-1, 1):
                x = ex * (ln / 2 - (T + POST / 2 if face % 2 == 0 else POST / 2))
                for dy in (-bh * 0.22, bh * 0.22):
                    iron.add(K.nail_head(0.0035, 0.0014), K.xform(rot @ Vector((x + random.uniform(-0.004, 0.004), y + dy, hz - 0.0006)),
                        rot @ K.rot_x(math.pi / 2)), seed=0.4)
    # Lid and floor: three laths each along x.
    for y, top in ((CY - T / 2, True), (T / 2, False)):
        for k in range(3):
            w = (CZ - 2 * 0.006) / 3
            z = -hz + 0.006 + w * (k + 0.5)
            b = K.plank((CX, T, w - 0.006), seed=30 + k + (0 if top else 9), warp=0.0012, rough=0.0008, split_ends=0.002)
            boards.add(b, K.xform((0, y + (0.0002 if top else 0), z)), seed=random.random(), axis=(1, 0, 0))
            if top:
                for ex in (-1, 1):
                    iron.add(K.nail_head(0.0035, 0.0014), K.xform((ex * (hx - T - POST / 2), CY - 0.0006, z + random.uniform(-0.01, 0.01))),
                        seed=0.4)
    boards.commit("crate_boards", 35)
    # Steel strap round the crate over the lid, front, floor and back (at x = 0.06), crimped at the front.
    sx = 0.06
    w, t = 0.019, 0.0009
    pts = []
    r = 0.004
    for (y, z) in ((CY + t, -hz - t), (CY + t, hz + t), (-t, hz + t), (-t, -hz - t)):
        pts.append((y, z))
    for i in range(4):
        (y0, z0), (y1, z1) = pts[i], pts[(i + 1) % 4]
        mid = Vector((sx, (y0 + y1) / 2, (z0 + z1) / 2))
        ln = math.hypot(y1 - y0, z1 - z0)
        if abs(z1 - z0) > abs(y1 - y0):
            band = K.box((w, t, ln + t))
        else:
            band = K.box((w, ln + t, t))
        iron.add(band, K.xform(tuple(mid)), seed=0.5)
    clip = K.box((w + 0.004, 0.028, 0.003))
    K.bevel(clip, 0.0008, 1)
    iron.add(clip, K.xform((sx, CY * 0.55, hz + t + 0.0015)), seed=0.5)
    for dy in (-0.008, 0.008):
        crimp = K.box((w + 0.005, 0.003, 0.0015))
        iron.add(crimp, K.xform((sx, CY * 0.55 + dy, hz + t + 0.0035)), seed=0.5)
    iron.commit("crate_iron", 40)
    # Lead seal on a twisted wire through the clip, hanging.
    seal = K.Part()
    wire = [Vector((sx - 0.006, CY * 0.55, hz + 0.004)), Vector((sx - 0.004, CY * 0.55 - 0.02, hz + 0.007)),
        Vector((sx, CY * 0.55 - 0.035, hz + 0.008))]
    seal.add(K.tube(wire, 0.0007, 5), seed=0.6)
    lead = K.cylinder(0.0095, 0.0095, 0.006, 16)
    K.bevel(lead, 0.0018, 2)
    K.jitter(lead, 0.0004, 200, 1.0)
    seal.add(lead, K.xform((sx, CY * 0.55 - 0.046, hz + 0.008), K.rot_x(math.pi / 2)), seed=0.62)
    seal.commit("crate_seal", 40)
    # Freight tag: a card with reinforced eyelet, tacked to the side at a slant, one corner lifted.
    tag = K.Part()
    card = K.box((0.08, 0.05, 0.0006))
    for v in card.verts:
        if v.co.x > 0.035 and v.co.y > 0.02:
            v.co.z += 0.004
    # On the right-hand side (+x), near the back top corner, clear of the stencilled "?".
    tag.add(card, K.xform((CX / 2 + 0.0012, CY - 0.07, -CZ / 2 + 0.085), K.rot_y(math.pi / 2) @ K.rot_z(0.12)), seed=0.7)
    tag.commit("crate_tag", 30, origin=(0, 0, 0))
    K.stats()
    K.export_glb(OUT / "sealed_crate.glb", "Molten Mates, made in Blender (tools/blender/sealed_crate.py)")


def pallet(side=1.14):
    random.seed(9)
    K.reset()
    wood = K.Part()
    nails = K.Part()
    rows = [-side / 2 + 0.0725, 0.0, side / 2 - 0.0725]
    # Bottom boards, nine blocks, three stringer boards, seven top boards: the layout StationKit.pallet had.
    for z in rows:
        b = K.plank((side, 0.022, 0.1), seed=z * 9, warp=0.002, rough=0.0008, split_ends=0.003)
        wood.add(b, K.xform((0, 0.011, z)), seed=random.random(), axis=(1, 0, 0))
        for x in rows:
            blk = K.box((0.145, 0.078, 0.1))
            K.bevel(blk, 0.004, 1)
            K.jitter(blk, 0.0012, 25, random.random() * 9)
            wood.add(blk, K.xform((x, 0.061, z)), seed=random.random(), axis=(0, 1, 0))
    for x in rows:
        b = K.plank((side, 0.022, 0.145), seed=x * 7 + 3, warp=0.002, rough=0.0008, split_ends=0.003)
        wood.add(b, K.xform((x, 0.111, 0), K.rot_y(math.pi / 2)), seed=random.random(), axis=(1, 0, 0))
    for i in range(7):
        z = -side / 2 + 0.06 + i * (side - 0.12) / 6
        b = K.plank((side, 0.022, 0.118), seed=40 + i, warp=0.003, rough=0.0009, split_ends=0.004)
        wood.add(b, K.xform((0, 0.133, z), K.rot_y(math.radians(random.uniform(-0.7, 0.7)))), seed=random.random(), axis=(1, 0, 0))
        for x in rows:
            for dz in (-0.035, 0.035):
                nails.add(K.nail_head(0.0045, 0.0015), K.xform((x + random.uniform(-0.02, 0.02), 0.1438, z + dz)), seed=0.4)
    wood.commit("pallet_wood", 35)
    nails.commit("pallet_nails", 40)
    K.stats()
    K.export_glb(OUT / "pallet.glb", "Molten Mates, made in Blender (tools/blender/sealed_crate.py)")


crate()
pallet()
print("wrote crate and pallet")
