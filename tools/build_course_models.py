"""Original M1 props. blender --background --factory-startup --python tools/build_course_models.py"""
from math import cos, pi, sin, tau
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_people import ball, box, clear, cyl, export, join, text, tube

INK, WHITE, GOLD, PINK, BLUE = "202044", "fff8e4", "ffb122", "ff3982", "26edff"
FACE = (pi / 2, 0, 0)


def pass_card():
    # A punched ticket with a heart, scalloped perforation and hanging holly.
    parts = [box((2.42, .26, 1.48), (0, 0, 0), PINK, round_=.12, low="a8116e"),
             box((2.19, .28, 1.26), (0, 0, 0), INK, round_=.1),
             box((.44, .31, 1.24), (.86, 0, 0), GOLD, round_=.07)]
    for i in range(-3, 4):
        parts.append(cyl(.045, .32, (.48, 0, i * .165), WHITE, rotation=FACE))
    for i in range(5):
        parts.append(box((.26, .33, .04 if i % 2 else .08), (.85, 0, -.44 + i * .13), INK))
    parts.append(text("M1", .29, (.85, -.17, .32), FACE, INK))
    for x in (-.52, -.06):
        parts.append(ball(.29, (x, -.16, .18), PINK, scale=(1, .38, 1)))
    parts.append(tube([(-.29, -.16, -.47), (-.29, -.16, .12)], [.02, .50], PINK, squash=.21, sides=16))
    parts.append(ball(.065, (-.59, -.254, .31), WHITE))
    return parts


def express():
    # Folding bus doors part around a big forward chevron.
    parts = [box((1.95, .4, 2.04), (0, 0, 0), BLUE, round_=.18, low="1371cb"),
             box((1.74, .44, 1.86), (0, 0, 0), INK, round_=.14)]
    for x in (-.39, .39):
        parts += [box((.7, .5, 1.56), (x, 0, -.03), BLUE, round_=.09),
                  box((.56, .53, .98), (x, 0, .15), INK, round_=.07),
                  box((.55, .54, .09), (x, 0, -.60), WHITE, round_=.04)]
    for x in (-.43, .08):
        parts.append(tube([(x, -.30, .54), (x + .35, -.30, .15), (x, -.30, -.24)], .115, WHITE))
    return parts


def luggage():
    parts = []
    for i, (x, z, width, tint) in enumerate([(-.08, .51, 1.84, "fa4b25"), (.13, 1.36, 1.52, GOLD), (-.10, 2.20, 1.26, "ff3958")]):
        parts.append(box((width, 1, .81), (x, 0, z), tint, "lit", .13, .24))
        for s in (-1, 1):
            parts += [box((.14, 1.04, .84), (x + s * width * .31, 0, z), INK, "lit", .055),
                      box((.14, .08, .22), (x + s * width * .31, -.53, z), WHITE, "glow", .025)]
            if not i:
                parts.append(ball(.15, (x + s * .62, -.28, .15), INK))
        parts.append(box((.56, .06, .39), (x, -.51, z), WHITE, "lit", .045, rotation=(0, .15, 0)))
        parts.append(text(["KRS", "M1", "JUL"][i], .21, (x, -.55, z), FACE, INK, "lit"))
    parts.append(tube([(-.41, 0, 2.58), (-.41, 0, 2.85), (.21, 0, 2.85), (.21, 0, 2.58)], .08, INK))
    return parts


def sled():
    parts = []
    for y in (-.44, .44):
        parts += [tube([(-1.42, y, .09), (1.05, y, .09), (1.31, y, .22), (1.44, y, .49)], .082, "ef302a", "glow"),
                  tube([(-.67, y, .1), (-.88, y, 1.88)], .078, GOLD, "lit"),
                  tube([(.65, y, .1), (.65, y, .58)], .074, GOLD, "lit")]
    parts += [tube([(-.88, -.65, 1.88), (-.88, .65, 1.88)], .09, "f65629", "lit"),
              box((1.86, 1.04, .21), (0, 0, .56), "db7842", "lit", .08),
              cyl(.16, .58, (0, 0, .93), "743822", "lit")]
    for i in range(3):
        r, z = .93 - i * .17, 1.05 + i * .64
        parts.append(cyl(r, 1.24, (0, 0, z + .62), "21b376", "lit", top=.04, sides=10, shade=.34))
        parts.append(cyl(r * .76, .7, (0, 0, z + .73), WHITE, "snow", top=.08, sides=10))
        for k in range(10):
            a = tau * k / 10
            parts.append(ball(.103, (r * .92 * cos(a), r * .92 * sin(a), z + .13), [GOLD, "ff3132"][k % 2], "glow"))
    parts.append(ball(.23, (0, 0, 3.54), GOLD, "glow"))
    return parts


for name, build in [("pass", pass_card), ("express", express), ("luggage", luggage), ("sled", sled)]:
    clear()
    export(name, [join(build(), name)])
