"""The sell crate with its chalkboard (game/scripts/foundry/visuals/crate_art.gd), modelled in Blender.

Storyboard (approved by the user, 14.12.2026): a slatted crate as on a scrapyard (Junkyard Simulator as the
comparison): boards of uneven width, a little warped, with splintered ends and nail heads, iron corner angles
nailed on; the chalkboard behind it gets a real frame with mitred corners, screws, a chalk ledge and two posts
on cross feet. The wood wool, the stencils and the chalk writing stay in the game.

Sizes are those of SellCrate (SIZE 1.2 x 0.7 x 0.9, its colliders) and crate_art.gd (slat rows at 0.11, 0.34
and 0.585, the board 0.78 x 0.5 at y 1.12 tilted back 0.08 rad behind the crate). Objects:

  crate_slats  crate_posts (corner posts, skids)  crate_iron (corner angles, nails)
  board_frame (frame, posts, feet, ledge)  board_screws

    PYTHONPATH=<bpy env> python3 tools/blender/sell_crate.py
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import foundry_kit as K  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/models/machinery/sell_crate.glb"

SIZE = (1.2, 0.7, 0.9)
HX, HZ = SIZE[0] / 2, SIZE[2] / 2
ROWS = (0.11, 0.34, 0.585)
SLAT_T = 0.022
POST = 0.075
# Chalkboard, as in crate_art.gd.
BOARD_W, BOARD_H, BOARD_Y = 0.78, 0.5, 1.12
BOARD_Z = -HZ - 0.09
BOARD_TILT = -0.08

random.seed(2024)
K.reset()


def crate():
    slats = K.Part()
    posts = K.Part()
    iron = K.Part()
    for sx in (-1, 1):
        for sz in (-1, 1):
            p = K.plank((SIZE[1], POST, POST), seed=sx * 2 + sz, warp=0.0008, rough=0.0007, split_ends=0.002)
            posts.add(p, K.xform((sx * (HX - 0.04), SIZE[1] / 2, sz * (HZ - 0.04)), K.rot_z(math.pi / 2)), seed=random.random())
    for x in (-HX + 0.12, HX - 0.12):
        sk = K.plank((SIZE[2] + 0.04, 0.035, 0.08), seed=x * 9, warp=0.002, split_ends=0.003)
        posts.add(sk, K.xform((x, 0.0175, 0), K.rot_y(math.pi / 2)), seed=random.random(), axis=(0, 0, 1))
    for row, y in enumerate(ROWS):
        for s in (-1, 1):
            # Long sides: one board each, of its own width, warped and a touch off level; nailed at both posts.
            w = random.uniform(0.155, 0.18)
            front = s > 0
            b = K.plank((SIZE[0] + 0.02, SLAT_T, w), seed=row * 3 + s, warp=0.0012 if front else 0.003,
                rough=0.0007, split_ends=0.004)
            m = K.xform((random.uniform(-0.006, 0.006), y + random.uniform(-0.004, 0.004), s * (HZ + 0.006)),
                K.rot_x(math.pi / 2) @ K.rot_y(math.radians(random.uniform(-0.8, 0.8))))
            slats.add(b, m, seed=random.random(), axis=(1, 0, 0))
            for ex in (-1, 1):
                for dy in (-w * 0.25, w * 0.25):
                    iron.add(K.nail_head(), K.xform((ex * (HX - 0.04) + random.uniform(-0.008, 0.008), y + dy,
                        s * (HZ + 0.006 + SLAT_T / 2 - 0.0008)), K.rot_x(s * math.pi / 2)), seed=0.4)
            # Short ends.
            w = random.uniform(0.155, 0.18)
            e = K.plank((SIZE[2] - 0.03, SLAT_T, w), seed=row * 5 + s + 40, warp=0.003, rough=0.0007, split_ends=0.004)
            m = K.xform((s * (HX + 0.006), y + random.uniform(-0.004, 0.004), random.uniform(-0.005, 0.005)),
                K.rot_y(math.pi / 2) @ K.rot_x(math.pi / 2))
            slats.add(e, m, seed=random.random(), axis=(0, 0, 1))
            for ez in (-1, 1):
                for dy in (-w * 0.25, w * 0.25):
                    iron.add(K.nail_head(), K.xform((s * (HX + 0.006 + SLAT_T / 2 - 0.0008), y + dy,
                        ez * (HZ - 0.04) + random.uniform(-0.008, 0.008)), K.rot_z(-s * math.pi / 2)), seed=0.4)
    for i in range(4):
        fb = K.plank((SIZE[0] - 0.06, 0.03, SIZE[2] / 4 - 0.014), seed=60 + i, warp=0.002, split_ends=0.002)
        slats.add(fb, K.xform((0, 0.05, -HZ + SIZE[2] / 8 * (2 * i + 1))), seed=random.random(), axis=(1, 0, 0))
    # Iron corner angles over the top of each post: bent strap, eased, nailed through both legs.
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = Vector((sx * (HX + 0.006 + SLAT_T / 2 + 0.003), SIZE[1] - 0.045, sz * (HZ + 0.006 + SLAT_T / 2 + 0.003)))
            outline = [(0.0, 0.0), (0.1, 0.0), (0.1, 0.003), (0.003, 0.003), (0.003, 0.1), (0.0, 0.1)]
            ang = K.prism(outline, 0.08)
            K.bevel(ang, 0.0009, 1, 60)
            K.jitter(ang, 0.0006, 40, random.random() * 9)
            # Outline in x-y, height along z: stand it up (z -> y) and point the legs back along the walls.
            turn = {(1, 1): math.pi / 2, (1, -1): math.pi, (-1, 1): 0.0, (-1, -1): -math.pi / 2}[(sx, sz)]
            iron.add(ang, K.xform(c, K.rot_y(turn) @ K.rot_x(-math.pi / 2)), seed=0.3)
            for along in (0.03, 0.07):
                for dy in (-0.022, 0.022):
                    iron.add(K.nail_head(0.004), K.xform(c + Vector((-sx * along, dy, 0.0)), K.rot_x(sz * math.pi / 2)), seed=0.45)
                    iron.add(K.nail_head(0.004), K.xform(c + Vector((0.0, dy, -sz * along)), K.rot_z(-sx * math.pi / 2)), seed=0.45)
    slats.commit("crate_slats", 35)
    posts.commit("crate_posts", 35)
    iron.commit("crate_iron", 40)


def along(a, b):
    """Transform that lays a plank (built along X) from point a to point b."""
    return K.xform((a + b) / 2, K.basis_y(b - a) @ K.rot_z(math.pi / 2))


def mitred(length, width, thick):
    """A frame member along X with both ends cut at 45 degrees (the inner edge shorter)."""
    h = length / 2
    outline = [(-h, width / 2), (h, width / 2), (h - width, -width / 2), (-h + width, -width / 2)]
    bar = K.prism(outline, thick)
    K.bevel(bar, 0.003, 2, 40)
    K.jitter(bar, 0.0005, 60, random.random() * 9)
    return bar


def board():
    frame = K.Part()
    screws = K.Part()
    tilt = K.rot_x(BOARD_TILT)
    centre = Vector((0, BOARD_Y, BOARD_Z))
    fw, ft = 0.05, 0.035
    for side, (pos, rot, length) in enumerate((
            ((0, BOARD_H / 2 + fw / 2 - 0.025, 0), K.rot_z(0), BOARD_W + fw),
            ((0, -BOARD_H / 2 - fw / 2 + 0.025, 0), K.rot_z(math.pi), BOARD_W + fw),
            ((BOARD_W / 2, 0, 0), K.rot_z(-math.pi / 2), BOARD_H + fw),
            ((-BOARD_W / 2, 0, 0), K.rot_z(math.pi / 2), BOARD_H + fw))):
        frame.add(mitred(length, fw, ft), K.xform(centre + tilt @ Vector(pos), tilt @ rot), seed=0.2 + side * 0.2,
            axis=tuple(rot @ Vector((1, 0, 0))))
    # Chalk ledge under the board.
    ledge = K.plank((BOARD_W * 0.6, 0.015, 0.05), seed=3.0, warp=0.0, rough=0.0004)
    frame.add(ledge, K.xform(centre + tilt @ Vector((0, -BOARD_H / 2 - 0.02, 0.035))), seed=0.5, axis=(1, 0, 0))
    # Two posts leaning back with the board (screwed to their fronts), each on a foot board with two braces.
    post_h = BOARD_Y + BOARD_H / 2 + 0.06
    for x in (-BOARD_W / 2 + 0.03, BOARD_W / 2 - 0.03):
        pivot = Vector((x, BOARD_Y, BOARD_Z - 0.045))
        bottom = pivot + tilt @ Vector((0, 0.03 - BOARD_Y, 0))
        top = pivot + tilt @ Vector((0, post_h + 0.03 - BOARD_Y, 0))
        p = K.plank((post_h, 0.05, 0.05), seed=x * 7, warp=0.001, split_ends=0.002)
        frame.add(p, along(bottom, top), seed=random.random(), axis=tuple((top - bottom).normalized()))
        foot = K.plank((0.34, 0.03, 0.06), seed=x * 3, warp=0.001, split_ends=0.003)
        frame.add(foot, K.xform((x, 0.015, bottom.z), K.rot_y(math.pi / 2)), seed=random.random(), axis=(0, 0, 1))
        for sz in (-1, 1):
            # From near the end of the foot up to the post, 0.2 m above the floor.
            lo = Vector((x, 0.035, bottom.z + sz * 0.15))
            hi = bottom + (top - bottom).normalized() * 0.2 + Vector((0, 0, sz * 0.027))
            brace = K.plank(((hi - lo).length, 0.022, 0.035), seed=x * 5 + sz, warp=0.0)
            frame.add(brace, along(lo, hi), seed=random.random(), axis=tuple((hi - lo).normalized()))
        for y in (BOARD_H / 2 - 0.0, -BOARD_H / 2 + 0.0):
            at = centre + tilt @ Vector((x, y, ft / 2 + 0.0008))
            head = K.lathe([(0.0, 0.0022), (0.0055, 0.0012), (0.0058, 0.0), (0.0, 0.0)], 12, closed=False)
            screws.add(head, K.xform(at, tilt @ K.rot_x(math.pi / 2)), seed=0.6)
            slot = K.box((0.009, 0.0012, 0.0012))
            screws.add(slot, K.xform(at + tilt @ Vector((0, 0, 0.0022)), tilt @ K.rot_z(random.uniform(0, math.pi))), seed=0.6)
    frame.commit("board_frame", 35)
    screws.commit("board_screws", 40)


crate()
board()
K.stats()
K.export_glb(OUT, "Molten Mates, made in Blender (tools/blender/sell_crate.py)")
print("wrote", OUT)
