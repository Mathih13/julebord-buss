"""Builds the low-poly game models. Run from the repo root:
blender --background --factory-startup --python tools/build_models.py [-- <contact-sheet.png>]

Blender +Y becomes Godot forward (-Z). Sizes are metres and match the collision boxes in the game.
"""
import math, os, sys
import bpy

# Superseded. tools/build_vehicles.py and tools/build_people.py write every model that the game loads.
# This script would overwrite those files with the old models, so it stops here. It stays as a reference.
sys.exit("tools/build_models.py is superseded. Use tools/build_vehicles.py and tools/build_people.py.")

OUT = "game/assets/models"


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for block in (bpy.data.meshes, bpy.data.curves):
        for item in list(block):
            block.remove(item)


def mat(name, colour, emission=0.0, roughness=0.6, metallic=0.0, alpha=1.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    rgb = tuple(int(colour[i:i + 2], 16) / 255 for i in (0, 2, 4))
    lin = tuple(c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb) + (1.0,)
    p.inputs["Base Color"].default_value = lin
    p.inputs["Roughness"].default_value = roughness
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Emission Color"].default_value = lin
    p.inputs["Emission Strength"].default_value = emission
    p.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        m.surface_render_method = "BLENDED"
    return m


def finish(obj, material, bevel=0.0):
    obj.data.materials.append(material)
    if bevel:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    return obj


def box(size, at, material, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, material, bevel)


def cyl(radius, depth, at, material, rotation=(0, 0, 0), top=None, vertices=16):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=radius if top is None else top,
                                    depth=depth, location=at, rotation=rotation)
    o = bpy.context.object
    bpy.ops.object.shade_smooth() if vertices > 12 else None
    return finish(o, material)


def ball(radius, at, material, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=8, radius=radius, location=at)
    o = bpy.context.object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    bpy.ops.object.shade_smooth()
    return finish(o, material)


def text(body, size, at, rotation, material, depth=0.01):
    bpy.ops.object.text_add(location=at, rotation=rotation)
    o = bpy.context.object
    o.data.body = body
    o.data.size = size
    o.data.align_x = "CENTER"
    o.data.align_y = "CENTER"
    o.data.extrude = depth
    o.data.materials.append(material)
    bpy.ops.object.convert(target="MESH")
    return o


def export(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_apply=True, use_selection=True)


def wheels(xs, ys, radius, width):
    tyre, hub = mat("tyre", "16181c", roughness=0.9), mat("hub", "9aa3ad", metallic=0.6)
    for x in xs:
        for y in ys:
            cyl(radius, width, (x, y, radius), tyre, (0, math.pi / 2, 0))
            cyl(radius * 0.5, width + 0.04, (x, y, radius), hub, (0, math.pi / 2, 0))


def bus():
    red, cream = mat("bus_red", "b3122a", roughness=0.35), mat("bus_cream", "f2e8d5", roughness=0.4)
    glass, dark = mat("bus_glass", "16222e", roughness=0.1, metallic=0.4), mat("bus_dark", "20242a")
    lamp, tail = mat("lamp", "fff4c8", emission=4.0), mat("tail", "ff2a1a", emission=3.0)
    sign = mat("sign", "ffb020", emission=3.0)
    box((2.55, 8.9, 1.15), (0, 0, 1.0), red, 0.06)           # skirt
    box((2.5, 8.8, 1.0), (0, 0, 2.0), glass, 0.04)            # window band
    box((2.55, 8.9, 0.42), (0, 0, 2.68), red, 0.08)           # roof: the chase camera sees this most
    box((1.9, 3.6, 0.3), (0, -0.6, 3.0), mat("bus_grey", "c9ced4"), 0.06)  # roof unit
    box((2.57, 8.92, 0.16), (0, 0, 1.42), cream)              # stripe
    for x in (-1.29, 1.29):                                   # window pillars
        for y in (-3.6, -2.0, -0.4, 1.2, 2.8):
            box((0.05, 0.14, 1.0), (x, y, 2.0), red)
    for y in (0.6, 3.1):                                      # doors on the right
        box((0.05, 1.3, 2.0), (1.29, y, 1.5), glass)
        box((0.06, 0.06, 2.0), (1.3, y, 1.5), dark)
    box((2.3, 0.05, 1.05), (0, 4.47, 2.0), glass)             # windscreen
    box((1.5, 0.06, 0.28), (0, 4.47, 2.72), sign)             # destination sign
    for x in (-0.95, 0.95):
        box((0.42, 0.06, 0.2), (x, 4.47, 0.95), lamp)
        box((0.36, 0.06, 0.4), (x, -4.47, 1.1), tail)
    box((2.2, 0.05, 0.9), (0, -4.47, 2.1), glass)
    wheels((-1.2, 1.2), (-2.6, 2.7), 0.52, 0.34)
    ink = mat("bus_ink", "f2e8d5", emission=0.2)
    # Fleet name on both sides, so the parody reads from the chase camera in corners.
    text("Agder Kaos Trafikk", 0.42, (1.3, -0.9, 1.0), (math.pi / 2, 0, math.pi / 2), ink)
    text("Agder Kaos Trafikk", 0.42, (-1.3, 0.2, 1.0), (math.pi / 2, 0, -math.pi / 2), ink)
    text("Agder Kaos Trafikk", 0.24, (0, -4.47, 0.7), (math.pi / 2, 0, 0), ink)
    export("bus")


def minibus():
    yellow, dark = mat("mini_yellow", "e8a917", roughness=0.35), mat("bus_dark", "20242a")
    glass, cream = mat("bus_glass", "16222e", roughness=0.1, metallic=0.4), mat("bus_cream", "f2e8d5", roughness=0.4)
    lamp, tail = mat("lamp", "fff4c8", emission=4.0), mat("tail", "ff2a1a", emission=3.0)
    box((2.15, 5.9, 0.95), (0, 0, 0.9), yellow, 0.08)
    box((2.1, 4.9, 0.85), (0, -0.4, 1.75), glass, 0.05)
    box((2.15, 5.0, 0.3), (0, -0.4, 2.3), yellow, 0.1)
    box((2.0, 1.0, 0.5), (0, 2.45, 1.55), yellow, 0.1)        # short bonnet
    box((1.9, 0.05, 0.75), (0, 2.1, 1.85), glass)
    box((2.17, 5.92, 0.12), (0, 0, 1.18), cream)
    box((1.1, 1.7, 0.16), (0, -0.6, 2.5), mat("bus_grey", "c9ced4"), 0.04)
    for x in (-0.68, 0.68):
        box((0.36, 0.06, 0.2), (x, 2.97, 1.0), lamp)
        box((0.3, 0.06, 0.34), (x, -2.97, 1.1), tail)
    box((1.8, 0.05, 0.7), (0, -2.86, 1.8), glass)
    wheels((-1.0, 1.0), (-1.85, 1.9), 0.42, 0.3)
    ink = mat("mini_ink", "20242a")
    text("Agder Kaos Trafikk", 0.3, (1.09, -0.2, 0.84), (math.pi / 2, 0, math.pi / 2), ink)
    text("Agder Kaos Trafikk", 0.3, (-1.09, -0.2, 0.84), (math.pi / 2, 0, -math.pi / 2), ink)
    text("Agder Kaos Trafikk", 0.17, (0, -2.97, 0.62), (math.pi / 2, 0, 0), ink)
    export("minibus")


def long_section(y0, y1):
    """One half of the articulated bus, from y0 to y1."""
    green, cream = mat("long_green", "1f7a55", roughness=0.35), mat("bus_cream", "f2e8d5", roughness=0.4)
    glass = mat("bus_glass", "16222e", roughness=0.1, metallic=0.4)
    length, mid = y1 - y0, (y0 + y1) / 2
    box((2.55, length, 1.15), (0, mid, 1.0), green, 0.06)
    box((2.5, length - 0.1, 1.0), (0, mid, 2.0), glass, 0.04)
    box((2.55, length, 0.42), (0, mid, 2.68), green, 0.08)
    box((2.57, length + 0.02, 0.16), (0, mid, 1.42), cream)
    for x in (-1.29, 1.29):
        y = y0 + 0.8
        while y < y1 - 0.4:
            box((0.05, 0.14, 1.0), (x, y, 2.0), green)
            y += 1.6


def longbus():
    glass, dark = mat("bus_glass", "16222e", roughness=0.1, metallic=0.4), mat("bus_dark", "20242a")
    lamp, tail = mat("lamp", "fff4c8", emission=4.0), mat("tail", "ff2a1a", emission=3.0)
    ink = mat("bus_ink", "f2e8d5", emission=0.2)
    long_section(-0.1, 7.5)
    box((2.3, 0.05, 1.05), (0, 7.47, 2.0), glass)
    box((1.5, 0.06, 0.28), (0, 7.47, 2.72), mat("sign", "ffb020", emission=3.0))
    for x in (-0.95, 0.95):
        box((0.42, 0.06, 0.2), (x, 7.47, 0.95), lamp)
    box((2.4, 0.9, 2.4), (0, -0.4, 1.7), dark, 0.05)          # bellows
    wheels((-1.2, 1.2), (1.2, 5.8), 0.52, 0.34)
    text("Agder Kaos Trafikk", 0.42, (1.3, 3.6, 1.0), (math.pi / 2, 0, math.pi / 2), ink)
    text("Agder Kaos Trafikk", 0.42, (-1.3, 3.6, 1.0), (math.pi / 2, 0, -math.pi / 2), ink)
    export("longbus_front")
    clear()
    long_section(-7.0, -0.4)
    for x in (-0.95, 0.95):
        box((0.36, 0.06, 0.4), (x, -7.03, 1.1), tail)
    box((2.2, 0.05, 0.9), (0, -7.03, 2.1), glass)
    wheels((-1.2, 1.2), (-5.3,), 0.52, 0.34)
    text("Agder Kaos Trafikk", 0.24, (0, -7.04, 0.7), (math.pi / 2, 0, 0), ink)
    export("longbus_rear")


def car(name, colour):
    paint, glass = mat(name, colour, roughness=0.3), mat("car_glass", "1b2a36", roughness=0.1)
    box((1.9, 4.3, 0.62), (0, 0, 0.62), paint, 0.1)
    box((1.7, 2.2, 0.56), (0, -0.2, 1.2), glass, 0.1)
    box((1.72, 2.0, 0.08), (0, -0.2, 1.5), paint)
    for x in (-0.62, 0.62):
        box((0.3, 0.05, 0.14), (x, 2.15, 0.72), mat("lamp", "fff4c8", emission=4.0))
        box((0.3, 0.05, 0.14), (x, -2.15, 0.72), mat("tail", "ff2a1a", emission=3.0))
    wheels((-0.9, 0.9), (-1.35, 1.35), 0.34, 0.22)
    export(name)


def cone():
    orange, white = mat("cone_orange", "ff5a0a"), mat("cone_white", "f4f4f4")
    box((0.62, 0.62, 0.06), (0, 0, 0.03), mat("cone_base", "20242a"))
    cyl(0.26, 0.42, (0, 0, 0.27), orange, top=0.17)
    cyl(0.17, 0.2, (0, 0, 0.58), white, top=0.125)
    cyl(0.125, 0.42, (0, 0, 0.89), orange, top=0.02)
    export("cone")


def nisse():
    red, white = mat("nisse_red", "c8152a", roughness=0.8), mat("nisse_white", "f6f3ec", roughness=0.9)
    skin, black = mat("nisse_skin", "eebb9c"), mat("nisse_black", "15171a")
    cyl(0.5, 1.15, (0, 0, 0.58), red, top=0.28)
    cyl(0.51, 0.1, (0, 0, 0.06), white)
    cyl(0.415, 0.1, (0, 0, 0.72), black)                       # belt
    ball(0.25, (0, 0, 1.33), skin)
    ball(0.21, (0, 0.14, 1.2), white, (1.05, 0.8, 1.15))       # beard
    cyl(0.27, 0.08, (0, 0, 1.5), white)
    cyl(0.25, 0.6, (0, -0.06, 1.76), red, (-0.3, 0, 0), top=0.03)
    ball(0.09, (0, -0.16, 2.04), white)
    for x in (-0.1, 0.1):
        ball(0.03, (x, 0.23, 1.38), black)
    for x in (-0.46, 0.46):
        cyl(0.11, 0.62, (x, 0, 0.82), red, (0, -x * 0.5, 0))
    export("nisse")


def snow():
    white = mat("snow", "eef3fb", roughness=0.95)
    for x, y, r in ((0, 0, 3.2), (2.6, 1.2, 2.2), (-2.5, -1.0, 2.4), (-1.2, 2.3, 2.0), (1.4, -2.3, 2.1)):
        ball(r, (x, y, 0), white, (1, 1, 0.34))
    export("snow")


def coffee():
    cup, lid = mat("cup", "f3ece0", emission=0.5), mat("lid", "4a2c17", emission=0.3)
    cyl(0.5, 1.3, (0, 0, 0.65), cup, top=0.68)
    cyl(0.71, 0.14, (0, 0, 1.36), lid)
    cyl(0.54, 0.46, (0, 0, 0.68), mat("sleeve", "b5651d", emission=0.5), top=0.62)
    export("coffee")


def clock():
    rim, face = mat("clock_rim", "1fa85a", emission=1.0), mat("clock_face", "f7fbf8", emission=0.8)
    hand = mat("clock_hand", "15171a")
    cyl(0.95, 0.24, (0, 0, 0), rim, (math.pi / 2, 0, 0), vertices=24)
    cyl(0.78, 0.28, (0, 0, 0), face, (math.pi / 2, 0, 0), vertices=24)
    for side in (1, -1):
        box((0.08, 0.04, 0.6), (0, side * 0.16, 0.3), hand)
        box((0.42, 0.04, 0.08), (0.21, side * 0.16, 0), hand)
    export("clock")


def double():
    gold = mat("gold", "ffc81f", emission=1.2, metallic=0.5, roughness=0.3)
    ink = mat("gold_ink", "3a2300")
    verts = []
    for i in range(10):
        r, a = (1.25 if i % 2 == 0 else 0.55), math.pi / 2 + i * math.pi / 5
        verts.append((r * math.cos(a), r * math.sin(a)))
    mesh = bpy.data.meshes.new("star")
    v = [(x, -0.14, z) for x, z in verts] + [(x, 0.14, z) for x, z in verts]
    faces = [list(range(9, -1, -1)), list(range(10, 20))] + [[i, (i + 1) % 10, (i + 1) % 10 + 10, i + 10] for i in range(10)]
    mesh.from_pydata(v, [], faces)
    o = bpy.data.objects.new("star", mesh)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(gold)
    text("x2", 0.72, (0, 0.17, -0.02), (math.pi / 2, 0, math.pi), ink, 0.02)
    text("x2", 0.72, (0, -0.17, -0.02), (math.pi / 2, 0, 0), ink, 0.02)
    export("double")


def ramp():
    """Wedge rising towards the direction of travel, with candy-cane stripes."""
    red, white = mat("ramp_red", "d3172e", emission=0.3), mat("ramp_white", "f5f5f5", emission=0.3)
    width, length, height, bands = 8.0, 9.0, 1.7, 6
    for i in range(bands):
        y0, y1 = -length / 2 + length * i / bands, -length / 2 + length * (i + 1) / bands
        z0, z1 = height * i / bands, height * (i + 1) / bands
        v = [(-width / 2, y0, 0), (width / 2, y0, 0), (width / 2, y1, 0), (-width / 2, y1, 0),
             (-width / 2, y0, z0), (width / 2, y0, z0), (width / 2, y1, z1), (-width / 2, y1, z1)]
        faces = [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (3, 2, 1, 0)]
        mesh = bpy.data.meshes.new(f"ramp{i}")
        mesh.from_pydata(v, [], faces)
        o = bpy.data.objects.new(f"ramp{i}", mesh)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(red if i % 2 == 0 else white)
    export("ramp")


def person(name, coat, hat):
    """Chunky waiting passenger, drawn a little oversized so they read from the bus."""
    jacket, beanie = mat(f"{name}_coat", coat, roughness=0.8), mat(f"{name}_hat", hat, roughness=0.8)
    cyl(0.42, 1.25, (0, 0, 0.75), jacket, top=0.3)
    ball(0.3, (0, 0, 1.62), mat("skin", "eebb9c"))
    cyl(0.31, 0.26, (0, 0, 1.84), beanie, top=0.16)
    ball(0.09, (0, 0, 2.0), mat("snow", "eef3fb", roughness=0.95))
    for x in (-0.42, 0.42):
        cyl(0.1, 0.7, (x, 0, 1.3), jacket, (0, x * 1.3, 0))  # Arms up, waving for the bus.
    export(name)


def shelter():
    steel, glass = mat("steel", "39424d", metallic=0.5), mat("shelter_glass", "bfe3f2", roughness=0.1, alpha=0.35)
    lit = mat("shelter_lit", "ffe8b0", emission=3.0)
    for x in (-2.0, 2.0):
        for y in (-0.6, 0.6):
            box((0.1, 0.1, 2.5), (x, y, 1.25), steel)
    box((4.5, 1.7, 0.14), (0, 0, 2.55), steel, 0.03)
    box((4.5, 1.7, 0.2), (0, 0, 2.72), mat("snow", "eef3fb", roughness=0.95), 0.08)
    box((4.0, 0.04, 1.9), (0, -0.6, 1.3), glass)
    box((1.6, 0.4, 0.08), (0, 0.0, 0.5), mat("bench", "6b4a2c"))
    box((3.8, 0.1, 0.1), (0, 0.5, 2.42), lit)
    box((0.1, 0.1, 3.2), (2.5, 0.8, 1.6), steel)
    box((0.7, 0.06, 0.5), (2.5, 0.8, 3.1), mat("stop_sign", "ffd23f", emission=1.0))
    export("shelter")


os.makedirs(OUT, exist_ok=True)
# The buses and the cars come from tools/build_vehicles.py. This script does not write those files.
for build in (cone, nisse, snow, coffee, clock, double, shelter, ramp,
              lambda: person("person_a", "2d62a8", "d3172e"), lambda: person("person_b", "2f8f5b", "ffd23f"),
              lambda: person("person_c", "b3122a", "2d62a8"), lambda: person("person_d", "e0a030", "6b3fa0")):
    clear()
    build()
print("MODELS OK", sorted(os.listdir(OUT)))

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if args:  # Contact sheet for a quick look.
    clear()
    spots = [("bus", -11, 0), ("car_grey", -5, 0), ("car_blue", -2, 0), ("cone", 0.5, 0), ("nisse", 2.2, 0), ("coffee", 4, 0),
             ("clock", 6, 0), ("double", 8.5, 0), ("shelter", 12.5, 0), ("snow", 2, -9)]
    for name, x, y in spots:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=f"{OUT}/{name}.glb")
        for o in set(bpy.data.objects) - before:
            if o.parent is None:
                o.location.x += x
                o.location.y += y
                if name in ("double", "clock"):
                    o.location.z += 1.6
                if name == "bus":
                    o.rotation_euler[2] += math.radians(50)
    scene = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, 0))
    bpy.context.object.data.materials.append(mat("floor", "dfe6ee"))
    bpy.ops.object.light_add(type="SUN", rotation=(0.9, 0.2, 0.6))
    bpy.context.object.data.energy = 3
    bpy.ops.object.camera_add(location=(1, -27, 11), rotation=(math.radians(70), 0, 0))
    scene.camera = bpy.context.object
    scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.8, 0.85, 0.9, 1)
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1600, 700
    scene.render.filepath = args[0]
    bpy.ops.render.render(write_still=True)
    print("SHEET OK")
