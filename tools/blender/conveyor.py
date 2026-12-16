"""The belt conveyor of the scrap line (game/scripts/foundry/auto/machine_art.gd, MachineArt.conveyor), modelled
in Blender as a kit: the line is as long as the hall puts it, so the game strings these parts along the belt.

Storyboard (stage U22, decided by Claude on the user's standing instruction of 15.12.2026; compared with the
sorting belts of Recycling Center Simulator and the lines of Find the Needle): side stringers of pressed C-channel
with sheet thickness, a hole row and bolted splice plates; carrying and return rolls on cast brackets (they turn
with the belt); a head drum with rubber lagging in pillow blocks and a shaft-mounted bevel gear motor with cooling
fins, fan cowl, terminal box and torque arm; a tail drum on take-up slides with tensioning screws; a welded hopper
of 4 mm plate with bent flanges, ribs and a striped rim.

Belt frame as in the game: +X runs up the belt from the tail drum (x = 0), +Y is up from the belt plane, +Z across
(the drive side). The belt is 0.52 m wide (half 0.26), its top run at y = 0.04, drums at y = -0.03. Objects:

  cv_stringer (one metre of both side channels from x = 0, galvanised; the game repeats it)  cv_splice (joint plates)
  cv_bracket (the two brackets of one roll station at x = 0, graphite)
  cv_roll (a roll, origin on its axis, axis Z; carrying and return)    cv_drum, cv_lagging (drum, origin on axis)
  cv_head_steel / cv_head_cast / cv_motor (head end at x = 0)    cv_tail (take-up at x = 0)
  cv_hopper / cv_hopper_yellow / cv_hopper_black (hopper frame: origin at the belt, opening up, +Z towards the
  furnace)

    PYTHONPATH=<bpy env> python3 tools/blender/conveyor.py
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
WIDTH = 0.52
HALF = WIDTH / 2
DRUM_Y = -0.03
DRUM_R = 0.066
ROLL_R = 0.03
SHEET = 0.004


def bx(size, pos, bev=0.002, rot=None):
    b = K.box(size)
    if bev:
        K.bevel(b, bev, 1)
    return b, K.xform(pos, rot)


def channel(length, s):
    """C-channel along x from 0: web at z = s*(HALF+0.012), flanges turned outwards with a lip."""
    z_web = s * (HALF + 0.012)
    o = s  # outwards
    # Outline in (z, y), drawn as a closed sheet section of thickness SHEET, extruded along x.
    w, top, bot, lip = 0.05, 0.058, -0.118, 0.016
    zi = z_web
    outer = [(zi, bot), (zi, top), (zi + o * w, top), (zi + o * w, top - lip), (zi + o * (w - SHEET), top - lip),
        (zi + o * (w - SHEET), top - SHEET), (zi + o * SHEET, top - SHEET), (zi + o * SHEET, bot + SHEET),
        (zi + o * (w - SHEET), bot + SHEET), (zi + o * (w - SHEET), bot + lip), (zi + o * w, bot + lip), (zi + o * w, bot)]
    if s < 0:
        outer = outer[::-1]
    # prism draws (x', y) extruded along z'; rot_y(-90) sends z' -> -x... use +90 then shift: z' -> +x, x' -> -z.
    pr = K.prism([(-z, y) for z, y in outer], length)
    K.bevel(pr, 0.0012, 1, 30)
    return pr, K.xform((length / 2, 0, 0), K.rot_y(math.pi / 2))


def build():
    random.seed(21)
    K.reset()

    # ---- one metre of stringer, both sides, with a splice plate and bolts at x = 0 and a hole row.
    st = K.Part()
    for s in (-1, 1):
        pr, m = channel(1.0, s)
        st.add(pr, m, seed=0.1)
        # Punched hole row every 0.1 m: rims pressed out of the web.
        for k in range(10):
            ring = K.torus(0.008, 0.0016, 12, 5)
            st.add(ring, K.xform((0.05 + k * 0.1, -0.03, s * (HALF + 0.012 - 0.0005)), K.rot_x(math.pi / 2)), seed=0.14)
    st.commit("cv_stringer", 35)
    # Splice plates with four bolts each side, for the joints between two stringer lengths (at x = 0).
    sp = K.Part()
    for s in (-1, 1):
        z = s * (HALF + 0.012 + SHEET + 0.003)
        p, m = bx((0.16, 0.13, 0.006), (0.0, -0.03, z), 0.002)
        sp.add(p, m, seed=0.12)
        for dx in (-0.05, 0.05):
            for dy in (-0.07, 0.01):
                b = K.cylinder(0.009, 0.009, 0.008, 6)
                sp.add(b, K.xform((dx, dy, z + s * 0.006), K.rot_x(math.pi / 2)), seed=0.13)
    sp.commit("cv_splice", 35)

    # ---- one roll station: a cast bracket each side for the carrying roll, a hanger for the return roll.
    br = K.Part()
    for s in (-1, 1):
        z = s * (HALF + 0.004)
        # Carrying-roll bracket: an L of 5 mm plate bolted to the top flange, slotted for the shaft.
        p, m = bx((0.06, 0.06, 0.006), (0.0, 0.03, s * (HALF - 0.006)), 0.0015)
        br.add(p, m, seed=0.2)
        p, m = bx((0.06, 0.006, 0.05), (0.0, 0.058 + 0.003, s * (HALF + 0.018)), 0.0015)
        br.add(p, m, seed=0.2)
        # Return-roll hanger below the channel.
        p, m = bx((0.05, 0.07, 0.006), (0.0, -0.14, s * (HALF + 0.012 + 0.006)), 0.0015)
        br.add(p, m, seed=0.21)
        for y in (0.061 + 0.004, ):
            for dx in (-0.018, 0.018):
                b = K.cylinder(0.006, 0.006, 0.006, 6)
                br.add(b, K.xform((dx, y, s * (HALF + 0.03))), seed=0.22)
    br.commit("cv_bracket", 35)

    # ---- roll: tube with pressed end caps and a shaft stub.
    roll = K.Part()
    L = WIDTH - 0.03
    body = K.lathe([(0.0, -L / 2 - 0.028), (0.008, -L / 2 - 0.028), (0.008, -L / 2), (ROLL_R - 0.004, -L / 2), (ROLL_R, -L / 2 + 0.004),
        (ROLL_R, L / 2 - 0.004), (ROLL_R - 0.004, L / 2), (0.008, L / 2), (0.008, L / 2 + 0.028), (0.0, L / 2 + 0.028)], 20)
    roll.add(body, K.xform((0, 0, 0), K.rot_x(math.pi / 2)), seed=0.3)
    for s in (-1, 1):
        cap = K.torus(ROLL_R - 0.01, 0.0025, 20, 5)
        roll.add(cap, K.xform((0, 0, s * (L / 2 + 0.0005)), K.rot_x(math.pi / 2)), seed=0.3)
    roll.commit("cv_roll", 35)

    # ---- drum: crowned shell, end discs, hub, shaft; lagging separate (rubber).
    drum = K.Part()
    Ld = WIDTH - 0.03
    shell = K.lathe([(0.0, -Ld / 2), (DRUM_R - 0.008, -Ld / 2), (DRUM_R - 0.006, -Ld / 2 + 0.004), (DRUM_R - 0.006, Ld / 2 - 0.004),
        (DRUM_R - 0.008, Ld / 2), (0.0, Ld / 2)], 32)
    drum.add(shell, K.xform((0, 0, 0), K.rot_x(math.pi / 2)), seed=0.4)
    shaft = K.cylinder(0.02, 0.02, WIDTH + 0.17, 16)
    drum.add(shaft, K.xform((0, 0, 0), K.rot_x(math.pi / 2)), seed=0.41)
    for s in (-1, 1):
        hub = K.lathe([(0.02, 0.0), (0.04, 0.0), (0.04, 0.025), (0.02, 0.03)], 20)
        drum.add(hub, K.xform((0, 0, s * Ld / 2), K.rot_x(s * math.pi / 2)), seed=0.42)
        for k in range(6):
            a = 2 * math.pi * k / 6
            b = K.cylinder(0.005, 0.005, 0.006, 6)
            drum.add(b, K.xform((math.cos(a) * 0.03, math.sin(a) * 0.03, s * (Ld / 2 + 0.028)), K.rot_x(math.pi / 2)), seed=0.42)
    drum.commit("cv_drum", 35)
    lag = K.Part()
    # Rubber lagging with diamond grooves: a ring of raised pads.
    rows, cols = 9, 22
    for i in range(rows):
        for j in range(cols):
            a = 2 * math.pi * (j + 0.5 * (i % 2)) / cols
            z = -Ld / 2 + 0.03 + (Ld - 0.06) * i / (rows - 1)
            pad = K.box((0.012, 0.007, 0.042))
            r = DRUM_R - 0.006 + 0.0035
            lag.add(pad, K.xform((math.cos(a) * r, math.sin(a) * r, z), K.rot_z(a - math.pi / 2) @ K.rot_y(0.55 if i % 2 else -0.55)), seed=0.45)
    sleeve = K.lathe([(DRUM_R - 0.0065, -Ld / 2 + 0.008), (DRUM_R - 0.003, -Ld / 2 + 0.01), (DRUM_R - 0.003, Ld / 2 - 0.01),
        (DRUM_R - 0.0065, Ld / 2 - 0.008)], 32, closed=False)
    lag.add(sleeve, K.xform((0, 0, 0), K.rot_x(math.pi / 2)), seed=0.45)
    lag.commit("cv_lagging", 35)

    # ---- head end at x = 0: pillow blocks both sides; bevel gear motor on +Z.
    cast = K.Part()
    steel = K.Part()
    for s in (-1, 1):
        z = s * (HALF + 0.045)
        base, m = bx((0.16, 0.016, 0.05), (0.0, DRUM_Y - 0.05, z), 0.003)
        cast.add(base, m, seed=0.5)
        house = K.lathe([(0.0, -0.025), (0.035, -0.025), (0.045, -0.018), (0.047, 0.0), (0.045, 0.018), (0.035, 0.025), (0.0, 0.025)], 28)
        cast.add(house, K.xform((0, DRUM_Y, z), K.rot_x(math.pi / 2)), seed=0.5)
        web, m = bx((0.07, 0.04, 0.04), (0.0, DRUM_Y - 0.03, z), 0.006)
        cast.add(web, m, seed=0.5)
        for dx in (-0.06, 0.06):
            b = K.cylinder(0.0085, 0.0085, 0.012, 6)
            steel.add(b, K.xform((dx, DRUM_Y - 0.038, z)), seed=0.52)
        nip = K.cylinder(0.003, 0.003, 0.014, 8)
        steel.add(nip, K.xform((0, DRUM_Y + 0.052, z)), seed=0.52)
        # Mounting plate welded to the stringer for the pillow block.
        p, m = bx((0.2, 0.1, 0.008), (0.0, DRUM_Y - 0.03, s * (HALF + 0.02)), 0.002)
        steel.add(p, m, seed=0.53)
    # Gearbox: a cast body hung on the shaft end, motor going back down the belt (-x).
    gz = HALF + 0.13
    gb = K.box((0.15, 0.16, 0.1))
    K.bevel(gb, 0.022, 3)
    cast.add(gb, K.xform((-0.03, DRUM_Y, gz)), seed=0.55)
    for k in range(5):
        rib = K.box((0.004, 0.13, 0.08))
        cast.add(rib, K.xform((-0.08 + k * 0.025, DRUM_Y, gz + 0.052)), seed=0.55)
    out_flange = K.lathe([(0.0, 0.0), (0.06, 0.0), (0.06, 0.012), (0.0, 0.012)], 24)
    cast.add(out_flange, K.xform((0, DRUM_Y, gz - 0.062), K.rot_x(math.pi / 2)), seed=0.55)
    cast.commit("cv_head_cast", 35)
    # Torque arm from the gearbox down to the stringer.
    a0 = Vector((-0.09, DRUM_Y - 0.05, gz - 0.02))
    a1 = Vector((-0.09, -0.112, HALF + 0.012 + 0.05 + 0.012))
    steel.add(K.tube([a0, a1], 0.009, 8), seed=0.56)
    rub = K.cylinder(0.016, 0.016, 0.022, 12)
    steel.add(rub, K.xform(tuple(a1), K.rot_z(math.pi / 2)), seed=0.56)
    # Lug welded under the stringer's bottom flange that the arm is pinned to.
    p, m = bx((0.05, 0.03, 0.03), (-0.09, -0.112, HALF + 0.012 + 0.05 + 0.012), 0.002)
    steel.add(p, m, seed=0.56)
    for k in range(8):
        a = 2 * math.pi * k / 8
        b = K.cylinder(0.005, 0.005, 0.006, 6)
        steel.add(b, K.xform((math.cos(a) * 0.045, DRUM_Y + math.sin(a) * 0.045, gz - 0.071), K.rot_x(math.pi / 2)), seed=0.57)
    steel.commit("cv_head_steel", 40)
    motor = K.Part()
    mx = -0.105
    body = K.lathe([(0.0, 0.0), (0.066, 0.0), (0.066, 0.01), (0.056, 0.014), (0.056, 0.2), (0.062, 0.205), (0.062, 0.26), (0.045, 0.265), (0.0, 0.265)], 28)
    motor.add(body, K.xform((mx, DRUM_Y, gz), K.rot_z(math.pi / 2)), seed=0.6)
    for k in range(14):
        a = 2 * math.pi * k / 14
        fin = K.box((0.17, 0.012, 0.003))
        motor.add(fin, K.xform((mx - 0.105, DRUM_Y + math.sin(a) * 0.06, gz + math.cos(a) * 0.06), K.rot_x(math.pi / 2 - a)), seed=0.6)
    for k in range(-2, 3):
        slot = K.box((0.004, 0.007, 0.07 - abs(k) * 0.014))
        motor.add(slot, K.xform((mx - 0.268, DRUM_Y + k * 0.016, gz)), seed=0.6)
    tb = K.box((0.08, 0.05, 0.07))
    K.bevel(tb, 0.007, 2)
    motor.add(tb, K.xform((mx - 0.09, DRUM_Y + 0.078, gz)), seed=0.61)
    gland = K.cylinder(0.01, 0.01, 0.024, 10)
    motor.add(gland, K.xform((mx - 0.135, DRUM_Y + 0.078, gz), K.rot_z(math.pi / 2)), seed=0.61)
    motor.commit("cv_motor", 35)

    # ---- tail at x = 0: take-up slides with screws and lock nuts.
    tail = K.Part()
    for s in (-1, 1):
        z = s * (HALF + 0.045)
        rail, m = bx((0.3, 0.014, 0.05), (-0.08, DRUM_Y + 0.04, z), 0.003)
        tail.add(rail, m, seed=0.7)
        rail, m = bx((0.3, 0.014, 0.05), (-0.08, DRUM_Y - 0.04, z), 0.003)
        tail.add(rail, m, seed=0.7)
        blk, m = bx((0.09, 0.066, 0.046), (0.0, DRUM_Y, z), 0.008)
        tail.add(blk, m, seed=0.71)
        end, m = bx((0.014, 0.1, 0.05), (-0.235, DRUM_Y, z), 0.003)
        tail.add(end, m, seed=0.7)
        screw = K.cylinder(0.008, 0.008, 0.2, 10)
        tail.add(screw, K.xform((-0.14, DRUM_Y, z), K.rot_z(math.pi / 2)), seed=0.72)
        for x in (-0.25, -0.22, -0.05):
            nut = K.cylinder(0.015, 0.015, 0.012, 6)
            tail.add(nut, K.xform((x, DRUM_Y, z), K.rot_z(math.pi / 2)), seed=0.72)
    tail.commit("cv_tail", 35)

    # ---- hopper: four sloped 4 mm plates with bent top flanges, ribs, a striped rim.
    hop = K.Part()
    yel = K.Part()
    blk = K.Part()
    top_w, bot_w, height, lean = 0.84, 0.46, 0.42, 0.38
    for k in range(4):
        rot = K.rot_y(k * math.pi / 2)
        # A trapezoid plate from the belt opening up to the rim.
        tw, bw = top_w + 0.02, bot_w + 0.02
        slant = math.hypot((top_w - bot_w) / 2, height)
        outline = [(-bw / 2, 0.0), (bw / 2, 0.0), (tw / 2, slant), (-tw / 2, slant)]
        plate = K.prism(outline, SHEET)
        K.bevel(plate, 0.001, 1, 30)
        run = (top_w - bot_w) / 2
        tilt = math.atan2(run, height)
        hop.add(plate, K.xform((0, 0, 0)) @ rot.to_4x4() @ K.xform((0, 0, -bot_w / 2)) @ K.rot_x(-tilt).to_4x4(), seed=0.8 + k * 0.01)
        # Two vertical ribs and a bent flange along the top.
        for r in (-0.2, 0.2):
            rib = K.box((0.012, slant, 0.03))
            K.bevel(rib, 0.002, 1)
            m = rot.to_4x4() @ K.xform((0, 0, -bot_w / 2)) @ K.rot_x(-tilt).to_4x4() @ K.xform((r, slant / 2, -0.016))
            hop.add(rib, m, seed=0.82)
        # Striped rim: angle iron round the top in yellow and black blocks.
        for q in range(8):
            seg = K.box((top_w / 8 + 0.001, 0.034, 0.034))
            K.bevel(seg, 0.004, 1)
            m = rot.to_4x4() @ K.xform(((q - 3.5) * top_w / 8, height + 0.017, -top_w / 2 - 0.017))
            (yel if (q + k) % 2 == 0 else blk).add(seg, m, seed=0.85)
        # Corner block closing the rim between this side and the next.
        cb = K.box((0.034, 0.034, 0.034))
        K.bevel(cb, 0.004, 1)
        blk.add(cb, rot.to_4x4() @ K.xform((top_w / 2 + 0.017, height + 0.017, -top_w / 2 - 0.017)), seed=0.85)
        # Weld seam down the corner between this plate and the next.
        c0 = rot @ Vector((bot_w / 2, 0.0, -bot_w / 2))
        c1 = rot @ Vector((top_w / 2, height, -top_w / 2))
        hop.add(K.tube([c0, c1], 0.004, 6), seed=0.83)
    hop.commit("cv_hopper", 35)
    yel.commit("cv_hopper_yellow", 35)
    blk.commit("cv_hopper_black", 35)

    K.stats()
    K.export_glb(OUT / "conveyor.glb", "Molten Mates, made in Blender (tools/blender/conveyor.py)")


if __name__ == "__main__":
    build()
