"""The mould box (game/scripts/foundry/visuals/mold_art.gd), modelled in Blender.

Storyboard (approved by the user, 11.12.2026): a flask of planks (two boards a side, eased edges, a hair of a
gap), skids underneath, iron angles on the corners with carriage bolts, two carry handles; and the rammed sand
of the top (its middle, 1.1 x 0.8 m, where the hammer lands) split in Blender into 14 pieces along real fracture faces, which fly out of the box when the
hammer breaks it open (MoldArt.shatter -> clod_spray.gd).

Sizes are those of mold_box.gd and mold_art.gd: bed 1.5 x 0.45 x 1.1 (top of the sand at 0.45), walls 0.08,
rim 0.06 above the sand. Objects:

  flask_wood     flask_iron
  clod_00 .. clod_13   pieces of the sand's top layer, each with its origin at its own centre

    PYTHONPATH=<bpy env> python3 tools/blender/mold_box.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/mold_box.glb"

BED = Vector((1.5, 0.45, 1.1))
WALL = 0.08
RIM = 0.06
CLODS = 14
SLAB = 0.11  # thickness of the sand layer that breaks out
BREAK = (1.1, 0.8)  # the part of the bed the hammer breaks up (x, z), round its middle

random.seed(2512)
K.reset()


def board(size):
    b = K.box(size)
    K.bevel(b, 0.006, 2)
    K.jitter(b, 0.0008, 12, random.random() * 10)
    return b


def flask_wood():
    part = K.Part()
    hx, hz = BED.x / 2, BED.z / 2
    h = BED.y + RIM
    low = 0.26
    for s in (-1.0, 1.0):
        for b in range(2):
            bh = low if b == 0 else h - low
            y = bh / 2 if b == 0 else low + bh / 2
            # Long sides run past the ends (the end boards sit between them), as a joiner builds a box.
            tilt = K.rot_y(math.radians(random.uniform(-0.4, 0.4))) @ K.rot_x(math.radians(random.uniform(-0.6, 0.6)))
            part.add(board((BED.x + WALL * 2, bh - 0.004, WALL)), K.xform((0, y, s * (hz + WALL / 2)), tilt), axis=(1, 0, 0))
            part.add(board((WALL, bh - 0.004, BED.z)), K.xform((s * (hx + WALL / 2), y, 0), K.rot_z(math.radians(random.uniform(-0.6, 0.6)))),
                axis=(0, 0, 1))
    # Skids underneath, sticking out a little at the ends.
    for z in (-hz + 0.1, hz - 0.1):
        part.add(board((BED.x + 0.3, 0.05, 0.08)), K.xform((0, 0.025, z)), axis=(1, 0, 0))
    return part.commit("flask_wood", 40)


def angle_iron(length):
    """L-section 90 x 90 x 6 mm along +Y, centred on y; its outer corner at the origin, legs along -x and +z."""
    t, w = 0.006, 0.09
    outline = [(0, 0), (-w, 0), (-w, -t), (-t, -t), (-t, -w), (0, -w)][::-1]
    bm = K.prism(outline, length)  # along z
    K.bevel(bm, 0.0015, 1, 30)
    bm.transform(K.xform(rot=K.rot_x(-math.pi / 2)))  # z -> y ... outline y -> z
    return bm


def flask_iron():
    part = K.Part()
    hx, hz = BED.x / 2, BED.z / 2
    h = BED.y + RIM
    ch = h - 0.06
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            corner = Vector((sx * (hx + WALL), 0, sz * (hz + WALL)))
            # The profile's legs run along -x and +z from its outer corner; turn it so they run back along
            # both faces of this corner, standing on the wood.
            turn = {(1, 1): -math.pi / 2, (1, -1): 0.0, (-1, 1): math.pi, (-1, -1): math.pi / 2}[(int(sx), int(sz))]
            at = corner + Vector((sx * 0.006, h / 2, sz * 0.006))
            part.add(angle_iron(ch), K.xform(at, K.rot_y(turn)), seed=random.random())
            for k in range(3):
                y = 0.08 + k * (ch - 0.06) * 0.5
                for leg in (Vector((-sx * 0.05, 0, 0)), Vector((0, 0, -sz * 0.05))):
                    out = Vector((sx, 0, 0)) if leg.x == 0 else Vector((0, 0, sz))
                    head = K.lathe([(0.0, 0.0), (0.012, 0.0), (0.011, 0.004), (0.006, 0.0075), (0.0, 0.008)], 14)
                    part.add(head, K.xform(corner + leg + out * 0.006 + Vector((0, y, 0)), K.basis_y(out)), seed=0.5)
    # Carry handles on both ends: round bar bent in a U, its ends welded onto plates.
    for s in (-1.0, 1.0):
        path = []
        for i in range(15):
            t = math.pi * i / 14
            path.append((s * (hx + WALL + 0.012 + math.sin(t) * 0.075), 0.35, math.cos(t) * 0.16))
        part.add(K.tube(path, 0.0125, 10), seed=0.3)
        for z in (-0.16, 0.16):
            plate = K.box((0.01, 0.07, 0.05))
            K.bevel(plate, 0.0025, 1)
            part.add(plate, K.xform((s * (hx + WALL + 0.005), 0.35, z)), seed=0.3)
    return part.commit("flask_iron", 40)


def voronoi_cells():
    """Seeds over the bed, a little shaken so the pieces differ in size."""
    pts = []
    cols, rows = 5, 3
    for i in range(cols):
        for j in range(rows):
            if len(pts) >= CLODS:
                break
            x = -BREAK[0] / 2 + (i + 0.5 + random.uniform(-0.3, 0.3)) * BREAK[0] / cols
            z = -BREAK[1] / 2 + (j + 0.5 + random.uniform(-0.3, 0.3)) * BREAK[1] / rows
            pts.append(Vector((x, 0, z)))
    return pts[:CLODS]


def clod(seeds, i):
    """Cell i of the slab: the box cut by the half-way planes to every other seed, then roughened (broken sand
    has no flat faces) and its edges crumbled."""
    top = BED.y
    bm = K.box((BREAK[0], SLAB, BREAK[1]), (0, top - SLAB / 2, 0))
    me = seeds[i]
    for k, other in enumerate(seeds):
        if k == i:
            continue
        mid = (me + other) / 2
        n = (other - me).normalized()
        # A fracture is not a plane: tilt it a little out of the vertical.
        n = (n + Vector((0, random.uniform(-0.25, 0.25), 0))).normalized()
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=mid + Vector((0, top - SLAB / 2, 0)), plane_no=n, clear_outer=True)
        bmesh.ops.holes_fill(bm, edges=bm.edges[:], sides=0)
    # Round the broken lumps (smoothed subdivision), then roughen them: the rammed top a little, the
    # fracture faces and the crumbling underside a lot.
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for _ in range(3):
        bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 0.03], cuts=1, smooth=0.12,
            use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for v in bm.verts:
        p = v.co
        amp = 0.005 if p.y > top - 0.006 else 0.02
        v.co = p + Vector((K.noise3(p, 11, i), K.noise3(p, 11, i + 0.5) * 0.7, K.noise3(p, 11, i + 0.9))) * amp
        v.co += Vector((K.noise3(p, 40, i + 3), K.noise3(p, 40, i + 4), K.noise3(p, 40, i + 5))) * amp * 0.4
    centre = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
    part = K.Part()
    part.add(bm, seed=random.random())
    return part.commit("clod_%02d" % i, 55, origin=tuple(centre))


flask_wood()
flask_iron()
seeds = voronoi_cells()
for i in range(len(seeds)):
    clod(seeds, i)
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/mold_box.py)")
print("wrote", OUT)
