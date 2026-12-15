"""Kit for the foundry station models (furnace, bellows, crucible, mould box): shapes are built in Godot's
frame (metres, Y up, +Z towards the viewer) so the numbers match the station scripts, and every object is one
mesh for one material of the game. The game keeps its own scan shaders (station_metal, station_clay, env_wood,
station_leather, ...), which lay the scan on from three sides in the object's own space; they need from the
model only the shape, the normals and, per vertex, COLOR = (seed, grain axis x, y, z) * 0.5 + 0.5 as
EnvMesh.merge writes it. The bellows leather is not in the model; Godot builds it (it needs its UVs for the fold shader).

    PYTHONPATH=<dir with bpy> python3 tools/blender/<model>.py

A `Part` collects pieces; each piece is a small bmesh with its own seed and grain axis, optionally bevelled,
moved into place and appended. `Part.commit(name)` makes the object (smooth shading, sharp edges above an
angle) under the right axes for the glTF exporter (which turns Blender's Z-up back into Y-up).
"""

import math
import random

import bpy  # first: it provides bmesh and mathutils

import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from mathutils.noise import noise as _noise  # noqa: E402

# Godot (x, y, z) -> Blender (x, -z, y); the exporter's Y-up turns it back.
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def noise3(p, freq=1.0, seed=0.0):
    """Perlin noise about -1..1 at point p."""
    return _noise(Vector(p) * freq + Vector((seed * 17.3, seed * 5.1, seed * 9.7)))


# ------------------------------------------------------------------ shapes (each in its own bmesh)

def lathe(profile, sides=48, deform=None, closed=True, arc=2 * math.pi, start=0.0):
    """Surface of revolution about +Y: profile of (radius, y). Angle 0 is +Z, as in StationKit.lathe.
    `closed`: the profile is a loop (a solid with wall thickness). `deform(pos, angle, i)` may move a point
    (i = index in the profile). UV = (angle / arc, distance along the profile)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    full = abs(arc - 2 * math.pi) < 1e-6
    cols = sides if full else sides + 1
    pts = list(profile)
    n = len(pts)
    dist = [0.0]
    for i in range(1, n):
        dist.append(dist[-1] + (Vector(pts[i]) - Vector(pts[i - 1])).length)
    grid = []
    for i, (r, y) in enumerate(pts):
        if r < 1e-6:
            # A point on the axis is one vertex (a pole), not a ring of coinciding ones.
            pole = bm.verts.new((0.0, y, 0.0))
            grid.append([pole] * cols)
            continue
        row = []
        for k in range(cols):
            a = start + arc * k / sides
            p = Vector((r * math.sin(a), y, r * math.cos(a)))
            if deform:
                p = Vector(deform(p, a, i))
            row.append(bm.verts.new(p))
        grid.append(row)
    rows = n if closed else n - 1
    for i in range(rows):
        i1 = (i + 1) % n
        d0 = dist[i]
        d1 = dist[i1] if i1 else dist[-1] + (Vector(pts[0]) - Vector(pts[-1])).length
        for k in range(sides):
            k1 = (k + 1) % cols
            corners = [(grid[i][k], k, d0), (grid[i][k1], k + 1, d0), (grid[i1][k1], k + 1, d1), (grid[i1][k], k, d1)]
            uniq = []
            for c in corners:
                if all(c[0] is not u[0] for u in uniq):
                    uniq.append(c)
            if len(uniq) < 3:
                continue
            try:
                f = bm.faces.new([c[0] for c in uniq])
            except ValueError:
                continue
            for loop, c in zip(f.loops, uniq):
                loop[uv].uv = (c[1] / sides, c[2])
    return bm


def tube(path, radius, sides=12, caps=True, radii=None, closed=False):
    """Round tube along a polyline with parallel-transport frames (no twist)."""
    bm = bmesh.new()
    path = [Vector(p) for p in path]
    n = len(path)
    tangents = []
    for i in range(n):
        t = Vector((0, 0, 0))
        if i < n - 1 or closed:
            t += (path[(i + 1) % n] - path[i]).normalized()
        if i > 0 or closed:
            t += (path[i] - path[i - 1]).normalized()
        tangents.append(t.normalized())
    ref = Vector((0, 1, 0)) if abs(tangents[0].dot(Vector((0, 1, 0)))) < 0.9 else Vector((1, 0, 0))
    nrm = tangents[0].cross(ref).normalized()
    rings = []
    for i in range(n):
        if i > 0:
            axis = tangents[i - 1].cross(tangents[i])
            if axis.length > 1e-6:
                ang = tangents[i - 1].angle(tangents[i])
                nrm = Matrix.Rotation(ang, 3, axis.normalized()) @ nrm
        nrm = (nrm - tangents[i] * nrm.dot(tangents[i])).normalized()
        b = tangents[i].cross(nrm).normalized()
        r = radii[i] if radii else radius
        rings.append([bm.verts.new(path[i] + (nrm * math.cos(2 * math.pi * k / sides) + b * math.sin(2 * math.pi * k / sides)) * r)
            for k in range(sides)])
    pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
    for a, b in pairs:
        for k in range(sides):
            k1 = (k + 1) % sides
            bm.faces.new((a[k], a[k1], b[k1], b[k]))
    if caps and not closed:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    return bm


def box(size, center=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(Vector(center)) @ Matrix.Diagonal((*size, 1)))
    return bm


def cylinder(r0, r1, height, sides=16):
    """Along +Y, centred on the origin (as EnvMesh.cylinder: top radius r0, bottom r1)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=sides, radius1=r1, radius2=r0, depth=height,
        matrix=Matrix.Rotation(-math.pi / 2, 4, "X"))
    return bm


def sphere(r, segs=12, rings=6):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=r)
    return bm


def torus(r_major, r_minor, segs=32, sides=8, squash=1.0):
    """Ring in the XZ plane around the origin; `squash` scales its tube along Y."""
    path = [Vector((math.sin(2 * math.pi * k / segs) * r_major, 0, math.cos(2 * math.pi * k / segs) * r_major)) for k in range(segs)]
    bm = tube(path, r_minor, sides, closed=True)
    if squash != 1.0:
        bmesh.ops.scale(bm, vec=(1, squash, 1), verts=bm.verts[:])
    return bm


def prism(outline, depth):
    """Closed outline (x, y) extruded along Z from -depth/2 to depth/2."""
    bm = bmesh.new()
    lo = [bm.verts.new((x, y, -depth / 2)) for x, y in outline]
    hi = [bm.verts.new((x, y, depth / 2)) for x, y in outline]
    bm.faces.new(lo[::-1])
    bm.faces.new(hi)
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    return bm


def bevel(bm, width, segments=2, angle=40.0):
    """Rounds every edge sharper than `angle` degrees (real parts have no knife edges)."""
    bm.normal_update()
    limit = math.cos(math.radians(angle))
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.link_faces[0].normal.dot(e.link_faces[1].normal) < limit]
    if edges:
        bmesh.ops.bevel(bm, geom=edges, offset=width, segments=segments, profile=0.5, affect="EDGES", clamp_overlap=True)
    return bm


def jitter(bm, amount, freq=30.0, seed=0.0):
    """Moves every vertex a little (noise, so neighbours move alike): nothing hand-made is exact."""
    for v in bm.verts:
        p = v.co
        v.co = p + Vector((noise3(p, freq, seed), noise3(p, freq, seed + 1.3), noise3(p, freq, seed + 2.6))) * amount
    return bm


def xform(pos=(0, 0, 0), rot=None, scale=None):
    """Transform from a position, a rotation (Matrix 3x3, or Euler degrees as a tuple) and a scale."""
    m = Matrix.Translation(Vector(pos))
    if rot is not None:
        if isinstance(rot, tuple):
            from mathutils import Euler
            rot = Euler([math.radians(a) for a in rot], "YXZ").to_matrix()
        m = m @ rot.to_4x4()
    if scale is not None:
        s = scale if isinstance(scale, (tuple, list)) else (scale, scale, scale)
        m = m @ Matrix.Diagonal((*s, 1))
    return m


def rot_y(a):
    return Matrix.Rotation(a, 3, "Y")


def rot_x(a):
    return Matrix.Rotation(a, 3, "X")


def rot_z(a):
    return Matrix.Rotation(a, 3, "Z")


def basis_y(axis):
    """Rotation whose local +Y points along `axis` (StationKit.basis_y)."""
    y = Vector(axis).normalized()
    ref = Vector((0, 0, -1)) if abs(y.dot(Vector((0, 0, -1)))) < 0.9 else Vector((1, 0, 0))
    x = y.cross(ref).normalized()
    z = x.cross(y)
    return Matrix((x, y, z)).transposed()


def arc_points(center, u, v, radius, a0, a1, steps):
    c, u, v = Vector(center), Vector(u), Vector(v)
    return [c + (u * math.cos(a0 + (a1 - a0) * i / steps) + v * math.sin(a0 + (a1 - a0) * i / steps)) * radius for i in range(steps + 1)]


# ------------------------------------------------------------------ workshop pieces

def plank(size, seed=0.0, warp=0.003, rough=0.0006, cuts=None, split_ends=0.0, ease=None):
    """A sawn board along X: size (length, thickness, width) centred on the origin, eased edges, cut into
    enough rows along its length to bow (`warp`, m at mid-length, cupped and twisted a little), with sawn
    roughness on every face (`rough`) and, with `split_ends` (m), ragged, splintered end grain. `ease` is the
    radius of the eased edges (default an eighth of the smaller section side)."""
    lx, ly, lz = size
    n = cuts if cuts is not None else max(2, int(lx / 0.05))
    bm = box(size)
    for k in range(1, n):
        x = -lx / 2 + lx * k / n
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(x, 0, 0), plane_no=(1, 0, 0))
    bevel(bm, min(ly, lz) * 0.12 if ease is None else ease, 1, 40)
    for v in bm.verts:
        p = v.co
        t = p.x / (lx / 2)  # -1..1 along the board
        bow = warp * (1 - t * t) * (0.6 + 0.4 * noise3((seed, 0, 0), 1.0, seed))
        twist = warp * 0.6 * t * (p.z / max(lz, 1e-6)) * noise3((seed, 1, 0), 1.0, seed)
        cup = warp * 0.3 * (2 * p.z / max(lz, 1e-6)) ** 2
        p.y += bow + twist + cup
        p += Vector((noise3(p, 60, seed), noise3(p, 60, seed + 1), noise3(p, 60, seed + 2))) * rough
        if split_ends and abs(t) > 0.97:
            p.x += noise3((p.y * 300, p.z * 90, seed), 1.0, seed) * split_ends
    return bm


def nail_head(r=0.0045, h=0.0018):
    """A round wire-nail head, slightly domed and hammered a touch off true."""
    bm = lathe([(0.0, h), (r * 0.6, h * 0.95), (r, h * 0.45), (r, 0.0), (0.0, 0.0)], 10, closed=False)
    jitter(bm, r * 0.06, 200, random.random() * 9)
    return bm


def brick(chip, size=(0.22, 0.065, 0.105)):
    """One brick with rounded edges, sometimes a corner knocked off."""
    sx, sy, sz = size
    b = box(size)
    if chip:
        corner = Vector((random.choice((-1, 1)) * sx / 2, sy / 2, random.choice((-1, 1)) * sz / 2))
        n = Vector((corner.x / (sx / 2), 1.0, corner.z / (sz / 2))).normalized()
        cut = random.uniform(0.012, 0.022)
        geom = b.verts[:] + b.edges[:] + b.faces[:]
        res = bmesh.ops.bisect_plane(b, geom=geom, plane_co=corner - n * cut, plane_no=n, clear_outer=True)
        edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.edgeloop_fill(b, edges=edges)
    bevel(b, 0.006, 2, 40)
    jitter(b, 0.0012, 25, random.random() * 10)
    return b


def round_rect(hx, hz, r, y=0.0, steps=6):
    """Closed path (list of Vector) round a rectangle of half-sizes hx, hz with corner radius r, at height y,
    starting on the +z side and running counter-clockwise seen from above."""
    pts = []
    for cx, cz, a0 in ((hx - r, hz - r, 0.0), (hx - r, -hz + r, 0.5 * math.pi), (-hx + r, -hz + r, math.pi),
            (-hx + r, hz - r, 1.5 * math.pi)):
        for k in range(steps + 1):
            a = a0 + 0.5 * math.pi * k / steps
            pts.append(Vector((cx + math.sin(a) * r, y, cz + math.cos(a) * r)))
    return pts


# ------------------------------------------------------------------ parts


def _check_grain(piece, axis):
    """Warns (on stderr) when a long piece gets a grain axis across its length: `axis` is in piece space,
    before `m` moves it, so a plank built along x and turned into place still takes (1, 0, 0)."""
    if not piece.verts:
        return
    lo = Vector([min(v.co[i] for v in piece.verts) for i in range(3)])
    hi = Vector([max(v.co[i] for v in piece.verts) for i in range(3)])
    ext = sorted(((hi - lo)[i], i) for i in range(3))
    if ext[2][0] < 2.5 * max(ext[1][0], 1e-6):
        return
    a = Vector(axis).normalized()
    if abs(a[ext[2][1]]) < 0.7:
        import inspect
        import sys
        f = inspect.stack()[2]
        print("GRAIN across piece: %s:%d axis %s, long side %s" % (f.filename.split("/")[-1], f.lineno,
            tuple(round(c, 2) for c in a), "xyz"[ext[2][1]]), file=sys.stderr)

class Part:
    """One object of the model: pieces for one material of the game."""

    def __init__(self):
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")
        self.uv = self.bm.loops.layers.uv.verify()

    def add(self, piece, m=None, seed=None, axis=(0, 1, 0), keep_uv=False):
        """Appends `piece` (a bmesh, freed here) moved by `m`. Seed 0..1 shifts the scan per piece (random if
        None); `axis` is the wood grain / fibre direction in piece space."""
        m = m if m is not None else Matrix.Identity(4)
        _check_grain(piece, axis)
        piece.transform(m)
        mesh = bpy.data.meshes.new("_piece")
        piece.to_mesh(mesh)
        piece.free()
        before = len(self.bm.faces)
        self.bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        self.bm.faces.ensure_lookup_table()
        s = random.random() if seed is None else seed
        a = (m.to_3x3() @ Vector(axis)).normalized()
        c = (s, a.x * 0.5 + 0.5, a.y * 0.5 + 0.5, a.z * 0.5 + 0.5)
        for f in self.bm.faces[before:]:
            for loop in f.loops:
                loop[self.col] = c
                if not keep_uv:
                    loop[self.uv].uv = (0.0, 0.0)
        return self

    def commit(self, name, smooth_angle=35.0, parent=None, origin=(0, 0, 0), recalc=True):
        """Makes the object `name`. `origin` (Godot frame) becomes the object's origin, so a moving part (the
        lid, the bellows board) turns about it in the game."""
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-7)
        if recalc:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.transform(Matrix.Translation(-Vector(origin)))
        bm.transform(TO_BLENDER)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        mesh.color_attributes.active_color = mesh.color_attributes["Color"]
        # The glTF exporter takes the colour set for rendering, not the one active for painting.
        mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        for poly in mesh.polygons:
            poly.use_smooth = True
        mesh.set_sharp_from_angle(angle=math.radians(smooth_angle))
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        if parent is not None:
            ob.parent = parent
        ob.location = TO_BLENDER @ Vector(origin)
        return ob


def empty(name, origin=(0, 0, 0)):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = TO_BLENDER @ Vector(origin)
    return ob


def export_glb(path, copyright=""):
    """All objects as one GLB (Y up); COLOR_0 carries seed and grain axis.
    Blender 5.3 writes the render colour set (see Part.commit) only with export_active_vertex_color_when_no_material.
    No materials: the game puts its own on."""
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_apply=True,
        export_cameras=False, export_lights=False, export_animations=False, export_materials="NONE",
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_active_vertex_color_when_no_material=True, export_copyright=copyright)


def stats():
    tris = 0
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            ob.data.calc_loop_triangles()
            n = len(ob.data.loop_triangles)
            tris += n
            print(f"  {ob.name:24s} {n:7d} tris")
    print(f"  total {tris} tris")
