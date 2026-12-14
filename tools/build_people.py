"""Builds the models of the PEOPLE module: passengers, the nisse, the bus shelter and the course items.
Run from the repo root:

  blender --background --factory-startup --python tools/build_people.py [-- name name ...]

Without names it builds everything. Names: passengers, nisse, shelter, cone, snow, ramp, coffee, clock, double.

Passengers and the nisse are Kenney "Mini Characters" (CC0), dressed for a December night: the script
recolours the clothes and adds hats, scarves and things to carry. The source models are in
game/assets/third_party/kenney/mini-characters/source_for_build.

Every model is one mesh with vertex colours. The material names are roles (people_matte, people_glow,
people_glass, ...). `game/people.gd` swaps them for the real materials, so the look is tuned in Godot.
Blender +Y becomes Godot forward (-Z). Sizes are metres, except the characters: they keep the Kenney scale
and `people.gd` scales them.
"""
import json, math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector

OUT = os.environ.get("PEOPLE_OUT", "game/assets/models")  # PEOPLE_OUT is for test builds.
KENNEY = "game/assets/third_party/kenney/mini-characters/source_for_build"
MANIFEST = os.path.join(os.environ.get("PEOPLE_OUT", "game/data"), "people_models.json")  # Read by game/people.gd.


# ---------------------------------------------------------------------------------------------- kit

def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.armatures, bpy.data.actions, bpy.data.images):
        for item in list(block):
            block.remove(item)


def srgb(colour):
    """'ff8800' or (r, g, b) in sRGB 0..1 -> tuple in sRGB 0..1."""
    if isinstance(colour, str):
        return tuple(int(colour[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return tuple(colour)


def linear(c):
    return tuple(v / 12.92 if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def role(name):
    """Material for a role. The colour comes from the vertex colours. Godot replaces these by name."""
    full = "people_" + name
    m = bpy.data.materials.get(full)
    if m:
        return m
    m = bpy.data.materials.new(full)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    p = nodes["Principled BSDF"]
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    links.new(attr.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = {"glass": 0.08, "metal": 0.35, "gloss": 0.3}.get(name, 0.8)
    p.inputs["Metallic"].default_value = 0.8 if name == "metal" else 0.0
    if name.startswith("glow"):
        links.new(attr.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = 2.0
    if name == "glass":
        p.inputs["Alpha"].default_value = 0.35
        m.surface_render_method = "BLENDED"
    return m


def paint(obj, colour, material="matte", shade=0.0, low=None, phase=1.0):
    """Fills the vertex colours of an object. `shade` darkens the bottom, like the Kenney colour map does.
    `low` is a second colour for the bottom. `phase` goes in the alpha: the running lights read it."""
    me = obj.data
    layer = me.color_attributes.get("Col") or me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    c = srgb(colour)
    b = srgb(low) if low else c
    zs = [v.co.z for v in me.vertices] or [0.0]
    bottom, top = min(zs), max(zs)
    for loop in me.loops:
        t = (me.vertices[loop.vertex_index].co.z - bottom) / (top - bottom) if top > bottom else 1.0
        k = 1.0 - shade * (1.0 - t)
        layer.data[loop.index].color_srgb = tuple((b[i] + (c[i] - b[i]) * t) * k for i in range(3)) + (phase,)
    me.materials.clear()
    me.materials.append(role(material))
    return obj


def apply_all(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for mod in list(obj.modifiers):
        if mod.type != "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)


def bevel(obj, width, segments=2):
    if width:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = width
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(40)
    return obj


def smooth(obj, angle=40.0):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
    return obj


def box(size, at, colour, material="matte", round_=0.0, shade=0.0, rotation=(0, 0, 0), segments=2, low=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=rotation)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    bevel(o, round_, segments)
    apply_all(o)
    if round_:
        smooth(o)
    return paint(o, colour, material, shade, low)


def cyl(radius, depth, at, colour, material="matte", top=None, sides=16, rotation=(0, 0, 0), round_=0.0, shade=0.0, flat=False):
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=radius, radius2=radius if top is None else top,
                                    depth=depth, location=at, rotation=rotation)
    o = bpy.context.object
    bevel(o, round_)
    apply_all(o)
    if not flat:
        smooth(o, 50.0)
    return paint(o, colour, material, shade)


def ball(radius, at, colour, material="matte", scale=(1, 1, 1), segments=12, rings=7, shade=0.0, flat=False):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=at)
    o = bpy.context.object
    o.scale = scale
    apply_all(o)
    if not flat:
        smooth(o, 80.0)
    return paint(o, colour, material, shade)


def tube(points, radii, colour, material="matte", sides=8, cap=True, shade=0.0, flat=False, squash=1.0, twist=0.0):
    """Lofts rings along a path. `radii` is one number or one per point. `squash` flattens the ring sideways."""
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * len(points)
    pts = [Vector(p) for p in points]
    bm = bmesh.new()
    rings = []
    up = Vector((0, 0, 1))
    side = None
    for i, p in enumerate(pts):
        ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if side is None:
            side = ahead.cross(up)
            if side.length < 1e-4:
                side = Vector((1, 0, 0))
        side = (side - ahead * side.dot(ahead)).normalized()  # Carry the frame along the path, so it does not flip.
        other = ahead.cross(side).normalized()
        ring = []
        for k in range(sides):
            a = twist + 2 * math.pi * (k + 0.5) / sides
            ring.append(bm.verts.new(p + (side * math.cos(a) * squash + other * math.sin(a)) * radii[i]))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("tube")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("tube", me)
    bpy.context.collection.objects.link(o)
    if not flat:
        smooth(o, 50.0)
    return paint(o, colour, material, shade)


def lathe(profile, at, colour, material="matte", sides=16, shade=0.0, flat=False):
    """Turns a profile of (radius, z) pairs round the Z axis."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r < 1e-5:
            rings.append([bm.verts.new((at[0], at[1], at[2] + z))])
        else:
            rings.append([bm.verts.new((at[0] + r * math.cos(2 * math.pi * k / sides), at[1] + r * math.sin(2 * math.pi * k / sides), at[2] + z)) for k in range(sides)])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            n = (k + 1) % sides
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                bm.faces.new((a[0], b[n], b[k]))
            elif len(b) == 1:
                bm.faces.new((a[k], a[n], b[0]))
            else:
                bm.faces.new((a[k], a[n], b[n], b[k]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("lathe")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("lathe", me)
    bpy.context.collection.objects.link(o)
    if not flat:
        smooth(o, 40.0)
    return paint(o, colour, material, shade)


def prism(outline, depth, at, colour, material="matte", round_=0.0, shade=0.0, rotation=(0, 0, 0)):
    """Extrudes a 2D outline (x, z) along Y. The outline is in the XZ plane, centred on `at`."""
    bm = bmesh.new()
    front = [bm.verts.new((x, -depth / 2, z)) for x, z in outline]
    back = [bm.verts.new((x, depth / 2, z)) for x, z in outline]
    n = len(outline)
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for k in range(n):
        bm.faces.new((front[k], back[k], back[(k + 1) % n], front[(k + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("prism")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("prism", me)
    bpy.context.collection.objects.link(o)
    o.location = at
    o.rotation_euler = rotation
    bevel(o, round_)
    apply_all(o)
    if round_:
        smooth(o)
    return paint(o, colour, material, shade)


def text(body, size, at, rotation, colour, material="matte", depth=0.01):
    bpy.ops.object.text_add(location=at, rotation=rotation)
    o = bpy.context.object
    o.data.body = body
    o.data.size = size
    o.data.align_x = "CENTER"
    o.data.align_y = "CENTER"
    o.data.extrude = depth
    bpy.ops.object.convert(target="MESH")
    apply_all(o)
    return paint(o, colour, material)


def move(obj, offset=(0, 0, 0), rotation=None, scale=None):
    if rotation:
        obj.rotation_euler = rotation
    if scale:
        obj.scale = scale
    obj.location = Vector(obj.location) + Vector(offset)
    apply_all(obj)
    return obj


def join(parts, name):
    parts = [p for p in parts if p is not None]
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    o.data.name = name
    return o


def export(name, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
        if o.type == "MESH" and o.data.color_attributes.get("Col"):  # The exporter writes the active colours only.
            o.data.color_attributes.active_color = o.data.color_attributes["Col"]
            o.data.color_attributes.render_color_index = o.data.color_attributes.find("Col")
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_apply=False,
                              export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_texcoords=False, export_tangents=False, export_yup=True)


# -------------------------------------------------------------------------------------------- people

SWATCHES = {(0, 1): "blue", (1, 1): "ltblue", (2, 1): "purple", (3, 1): "pink", (4, 1): "ltpink",
            (0, 2): "peach", (1, 2): "brown", (2, 2): "tan", (3, 2): "cream", (4, 2): "green", (5, 2): "yellow",
            (6, 2): "orange", (7, 2): "red", (0, 3): "gold", (1, 3): "slate", (2, 3): "lavender", (3, 3): "charcoal",
            (4, 3): "grey", (5, 3): "dkgrey", (6, 3): "bluegrey", (7, 3): "white"}
SKIN = ("tan", "brown", "cream")


def load_character(base):
    """Imports a Kenney character and returns (armature, mesh): one mesh, vertex colours, no animation."""
    bpy.ops.import_scene.gltf(filepath=f"{KENNEY}/character-{base}.glb", bone_heuristic="BLENDER")
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.parent != rig:
            bpy.data.objects.remove(o)  # The importer leaves a bone shape behind.
    rig.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    for bone in rig.pose.bones:
        bone.location, bone.rotation_quaternion, bone.scale = (0, 0, 0), (1, 0, 0, 0), (1, 1, 1)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    body = join(sorted(meshes, key=lambda o: o.name), "body")
    image = next(i for i in bpy.data.images if i.name.startswith("colormap"))
    width, height = image.size
    pixels = list(image.pixels)

    def pixel(x, y):
        i = (min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)) * 4
        return pixels[i:i + 3]

    me = body.data
    uv = me.uv_layers[0].data
    layer = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    names = [g.name for g in body.vertex_groups]
    faces = []
    for poly in me.polygons:
        u = sum(uv[l].uv[0] for l in poly.loop_indices) / poly.loop_total
        v = sum(uv[l].uv[1] for l in poly.loop_indices) / poly.loop_total
        cell = (int(u * 8), int((1 - v) * 4))
        weights = {}
        for vi in poly.vertices:
            for g in me.vertices[vi].groups:
                weights[names[g.group]] = weights.get(names[g.group], 0.0) + g.weight
        shades = []
        for l in poly.loop_indices:
            x, y = int(uv[l].uv[0] * width), int(uv[l].uv[1] * height)
            here = pixel(x, y)
            top = pixel(x, int((1 - cell[1] / 4) * height) - 2)  # The top of the swatch is its full colour.
            layer.data[l].color_srgb = (here[0], here[1], here[2], 1.0)
            shades.append(tuple(min(here[k] / top[k], 1.0) if top[k] > 0.02 else 1.0 for k in range(3)))
        co = [me.vertices[vi].co for vi in poly.vertices]
        faces.append({"poly": poly.index, "loops": list(poly.loop_indices), "bone": max(weights, key=weights.get),
                      "swatch": SWATCHES.get(cell, "?"), "shades": shades,
                      "lo": Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co))),
                      "hi": Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))})
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.materials.clear()
    me.materials.append(role("matte"))
    return rig, body, faces


def tint(body, face, colour, keep_shade=True):
    layer = body.data.color_attributes["Col"]
    c = srgb(colour)
    for l, s in zip(face["loops"], face["shades"]):
        k = s if keep_shade else (1, 1, 1)
        layer.data[l].color_srgb = (c[0] * k[0], c[1] * k[1], c[2] * k[2], 1.0)


def darker(colour, k):
    return tuple(v * k for v in srgb(colour))


def dress(body, faces, look):
    """Winter clothes on the Kenney body: long sleeves, mittens, trousers and boots."""
    skin = max(SKIN, key=lambda s: sum(1 for f in faces if f["bone"] == "head" and f["swatch"] == s))
    legs = [f for f in faces if f["bone"].startswith("leg")]
    for f in faces:
        bone = f["bone"]
        if bone.startswith("arm"):
            hand = min(abs(f["lo"].x), abs(f["hi"].x)) >= 0.235 and max(abs(f["lo"].x), abs(f["hi"].x)) <= 0.385 and f["lo"].z > 0.225 and f["hi"].z < 0.345
            if hand:
                if look.get("mittens"):
                    tint(body, f, look["mittens"])
                elif f["swatch"] not in SKIN:
                    tint(body, f, {"tan": "f4c09a", "brown": "a8603f", "cream": "fbe2c6"}[skin])
            else:
                cuff = max(abs(f["lo"].x), abs(f["hi"].x)) > 0.2 and look.get("cuff")
                tint(body, f, look["cuff"] if cuff else look["coat"])
        elif bone == "torso":
            hem = f["hi"].z <= 0.215
            if hem:
                tint(body, f, look.get("hem", darker(look["coat"], 0.8)))
            elif f["hi"].y < -0.075 and abs(f["lo"].x) < 0.05 and abs(f["hi"].x) < 0.05 and look.get("zip"):
                tint(body, f, look["zip"])
            else:
                tint(body, f, look["coat"])
        elif bone.startswith("leg"):
            if f["hi"].z <= 0.035:
                tint(body, f, look.get("sole", "1c1a1a"))
            elif f["hi"].z <= 0.095 or (f["lo"].y < -0.085 and f["hi"].z <= 0.15):
                tint(body, f, look.get("boots", "2b2523"))
            else:
                tint(body, f, look["trousers"])
        elif bone == "head":
            if look.get("hair") and f["swatch"] == look.get("hair_from"):
                tint(body, f, look["hair"])
            for swatch, colour in look.get("head", {}).items():
                if f["swatch"] == swatch:
                    tint(body, f, colour)
    del legs


def trim(body, faces, above=None):
    """Removes hair that would stick through a hat, and anything on the arms that is not a sleeve or a hand."""
    doomed = [f["poly"] for f in faces if f["bone"] == "head" and above is not None and f["lo"].z >= above]
    doomed += [f["poly"] for f in faces if f["bone"].startswith("arm") and (max(abs(f["lo"].x), abs(f["hi"].x)) > 0.39 or f["swatch"] == "lavender")]
    if not doomed:
        return
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in doomed], context="FACES")
    bm.to_mesh(body.data)
    bm.free()


def bind(body, parts, bone):
    """Joins loose parts to the body mesh and hangs them on one bone."""
    for part in parts:
        if part is None:
            continue
        group = part.vertex_groups.new(name=bone)
        group.add(range(len(part.data.vertices)), 1.0, "REPLACE")
    join([body] + [p for p in parts if p is not None], "body")


def nisselue(colour="c8152a", fur="f4f1ea", lean=1.0, size=1.0):
    """Floppy red hat with a fur rim and a pompom. Sits on the Kenney head (top at z 0.66)."""
    s = size
    band = box((0.5 * s, 0.37 * s, 0.085), (0, 0, 0.615), fur, round_=0.03, shade=0.1)
    path = [(0, 0, 0.64), (0.0, 0.005, 0.74), (0.035 * lean, 0.02, 0.84), (0.11 * lean, 0.04, 0.92), (0.2 * lean, 0.05, 0.94),
            (0.275 * lean, 0.055, 0.89), (0.31 * lean, 0.06, 0.81)]
    radii = [0.225 * s, 0.19 * s, 0.145 * s, 0.105 * s, 0.075, 0.055, 0.04]
    cone = tube(path, radii, colour, sides=8, shade=0.12, squash=1.0)
    pom = blob(0.068, (0.315 * lean, 0.06, 0.765), fur, detail=1)
    return [band, cone, pom]


def beanie(colour, rim, pom=None):
    """Knitted hat ("topplue"): a dome with a folded rim, and a pompom for most."""
    dome = [(0.262, 0.0), (0.262, 0.05), (0.25, 0.1), (0.215, 0.15), (0.15, 0.19), (0.07, 0.212), (0.0, 0.218)]
    cap = lathe(dome, (0, 0, 0.6), colour, sides=12, shade=0.12)
    move(cap, scale=(1.0, 0.76, 1.0))
    fold = lathe([(0.262, 0.0), (0.282, 0.012), (0.282, 0.075), (0.262, 0.088)], (0, 0, 0.565), rim, sides=12)
    move(fold, scale=(1.0, 0.76, 1.0))
    parts = [cap, fold]
    if pom:
        parts.append(blob(0.066, (0, 0, 0.855), pom, detail=1))
    return parts


def earmuffs(colour, band="2a2a30"):
    arc = [(0.25 * math.cos(a), 0.0, 0.5 + 0.21 * math.sin(a)) for a in [math.radians(d) for d in range(0, 181, 30)]]
    parts = [tube(arc, 0.018, band, sides=6)]
    for x in (-0.255, 0.255):
        parts.append(cyl(0.085, 0.07, (x, 0, 0.49), colour, sides=10, rotation=(0, math.pi / 2, 0), round_=0.02))
    return parts


def antlers(band="7a4a2a", colour="9a6a3c"):
    parts = [box((0.47, 0.04, 0.03), (0, -0.02, 0.675), band, round_=0.01)]
    for sx in (-1, 1):
        parts.append(tube([(0.12 * sx, -0.02, 0.68), (0.15 * sx, -0.02, 0.78), (0.21 * sx, -0.02, 0.86)], [0.028, 0.024, 0.016], colour, sides=6))
        parts.append(tube([(0.15 * sx, -0.02, 0.77), (0.1 * sx, -0.02, 0.85)], [0.02, 0.013], colour, sides=6))
        parts.append(tube([(0.18 * sx, -0.02, 0.82), (0.25 * sx, -0.02, 0.83)], [0.018, 0.012], colour, sides=6))
    return parts


def scarf(colour, stripe=None, side=1):
    ring = box((0.37, 0.33, 0.085), (0, 0.02, 0.335), colour, round_=0.035, shade=0.1)
    tail = box((0.085, 0.045, 0.15), (0.075 * side, -0.135, 0.255), colour, round_=0.015, shade=0.1)
    parts = [ring, tail]
    if stripe:
        parts.append(box((0.089, 0.049, 0.03), (0.075 * side, -0.135, 0.215), stripe))
    return parts


def red_nose(colour="e2574c"):
    return [box((0.055, 0.04, 0.05), (0, -0.175, 0.455), colour, round_=0.018)]


SHOULDER = {1: Vector((0.0999, 0.017, 0.288)), -1: Vector((-0.0999, 0.017, 0.288))}
HAND_REACH = 0.21  # From the shoulder to the middle of the hand.


def hand_at(hand, angle):
    """Middle of the hand when the arm hangs `angle` degrees below level. `hand` is 1 for left (+X), -1 for right."""
    a = math.radians(angle)
    return SHOULDER[hand] + Vector((hand * HAND_REACH * math.cos(a), -0.057, -HAND_REACH * math.sin(a)))


def to_rest(parts, hand, angle):
    """Turns parts drawn for a hanging arm back to the rest pose, where the arm points sideways."""
    turn = Matrix.Rotation(-math.radians(angle) * hand, 4, "Y")
    pivot = Matrix.Translation(SHOULDER[hand])
    for part in parts:
        part.matrix_world = pivot @ turn @ pivot.inverted() @ part.matrix_world
        apply_all(part)
    return parts


SKI_ANGLE = 38.0
BAG_ANGLE = 72.0


def skis(colour="d8343a", base="f1ead8", hand=-1):
    """A pair of skis that stand on the ground, held at arm's length. "Har du plass til en ski?" """
    grip = hand_at(hand, SKI_ANGLE)
    parts = []
    for i, dy in enumerate((-0.03, 0.03)):
        x = grip.x + hand * (0.075 + i * 0.012)
        y = grip.y + dy
        outline = [(-0.009, 0.0), (0.009, 0.0), (0.009, 0.78), (0.0, 0.84), (-0.03, 0.885), (-0.036, 0.88), (-0.014, 0.835), (-0.009, 0.78)]
        ski = prism([(px * -hand, pz) for px, pz in outline], 0.05, (x, y, 0.0), colour if i == 0 else darker(colour, 0.85))
        parts.append(ski)
        parts.append(box((0.006, 0.052, 0.5), (x + 0.011 * hand, y, 0.42), base))
    parts.append(box((0.03, 0.14, 0.03), (grip.x + hand * 0.08, grip.y, 0.46), "2a2a30", round_=0.008))   # strap
    parts.append(box((0.03, 0.14, 0.03), (grip.x + hand * 0.08, grip.y, 0.12), "2a2a30", round_=0.008))
    return to_rest(parts, hand, SKI_ANGLE)


def gift_bag(bag="e6d5b0", gift="1f8f4e", ribbon="ffd23f", hand=1):
    """A paper bag with a present in it, hanging from the hand."""
    grip = hand_at(hand, BAG_ANGLE)
    x, y, z = grip.x + 0.01 * hand, grip.y, grip.z - 0.045
    parts = [box((0.1, 0.2, 0.17), (x, y, z - 0.105), bag, round_=0.008, shade=0.12),
             box((0.07, 0.09, 0.09), (x, y - 0.03, z - 0.03), gift, round_=0.008),
             box((0.074, 0.022, 0.094), (x, y - 0.03, z - 0.03), ribbon),
             box((0.05, 0.06, 0.07), (x, y + 0.055, z - 0.04), "c8152a", round_=0.008),
             tube([(x, y - 0.06, z - 0.03), (x, y - 0.03, z + 0.035), (x, y + 0.03, z + 0.035), (x, y + 0.06, z - 0.03)], 0.008, "8a6a44", sides=5)]
    return to_rest(parts, hand, BAG_ANGLE)


def present(colour="c8152a", ribbon="ffd23f", hand=1):
    """A wrapped present on a string."""
    grip = hand_at(hand, BAG_ANGLE)
    x, y, z = grip.x + 0.01 * hand, grip.y, grip.z - 0.14
    parts = [box((0.15, 0.15, 0.13), (x, y, z), colour, round_=0.012, shade=0.1),
             box((0.154, 0.04, 0.134), (x, y, z), ribbon),
             box((0.04, 0.154, 0.134), (x, y, z), ribbon),
             blob(0.03, (x, y - 0.025, z + 0.08), ribbon, detail=1, scale=(0.8, 1.2, 0.8)),
             blob(0.03, (x, y + 0.025, z + 0.08), ribbon, detail=1, scale=(0.8, 1.2, 0.8)),
             tube([(x, y, z + 0.065), (x, y, z + 0.14)], 0.006, ribbon, sides=5)]
    return to_rest(parts, hand, BAG_ANGLE)


# Coat, trousers, hat and scarf colours for a Norwegian December. Each passenger is one row.
PASSENGERS = [
    # base, coat, trousers, extras
    dict(base="male-d", coat="c0392b", trousers="27324a", mittens="2b2b33", hat=("nisselue",), scarf=("f1ead8", None)),
    dict(base="female-d", coat="2f5d8a", trousers="2a2a30", mittens="f1ead8", hat=("beanie", "f1ead8", "e7dcc4", "c8152a"), scarf=("c8152a", "f1ead8")),
    dict(base="male-a", coat="3d6b4f", trousers="33302e", mittens="d9a441", hat=("beanie", "d9a441", "b9862d", None), scarf=None, carry="skis"),
    dict(base="female-b", coat="e3b23c", trousers="2f3b52", mittens="7a3b69", hat=("nisselue",), scarf=("7a3b69", None), carry="gift_bag"),
    dict(base="male-e", coat="4a4e69", trousers="22252e", mittens=None, hat=("antlers",), scarf=("c8152a", None), nose=True),
    dict(base="female-e", coat="b83280", trousers="23262d", mittens="f1ead8", hat=("earmuffs", "f1ead8"), scarf=("f1ead8", "b83280")),
    dict(base="male-f", coat="1f7a6b", trousers="3a2f2a", mittens="2b2b33", hat=("beanie", "c8152a", "f1ead8", "f1ead8"), scarf=None),
    dict(base="female-f", coat="6c4f9c", trousers="2a2a30", mittens="e3b23c", hat=("nisselue",), scarf=("e3b23c", None), carry="present"),
    dict(base="male-g", coat="7a4a2a", trousers="2f3b52", mittens="2b2b33", hat=("beanie", "2f5d8a", "24476b", "f1ead8"), scarf=("d9a441", None)),
    dict(base="female-c", coat="d9534f", trousers="33302e", mittens="27324a", hat=("beanie", "27324a", "1c2436", "d9534f"), scarf=("27324a", "f1ead8")),
    dict(base="male-b", coat="2b2b33", trousers="3b4252", mittens="c8152a", hat=("nisselue",), scarf=("3d6b4f", None)),
    dict(base="female-a", coat="f1ead8", trousers="2f3b52", mittens="c8152a", hat=("earmuffs", "c8152a"), scarf=("c8152a", None), carry="gift_bag"),
    dict(base="male-d", coat="e07b39", trousers="2a2a30", mittens="2b2b33", hat=("beanie", "2a2a30", "1b1b20", None), scarf=("f1ead8", None), nose=True),
    dict(base="female-d", coat="3d6b4f", trousers="27324a", mittens="e3b23c", hat=("nisselue",), scarf=None, carry="present"),
    dict(base="male-a", coat="2f5d8a", trousers="23262d", mittens="f1ead8", hat=("nisselue",), scarf=("f1ead8", "c8152a")),
    dict(base="female-b", coat="8fb8de", trousers="2a2a30", mittens="f1ead8", hat=("beanie", "f1ead8", "d9d0bb", "8fb8de"), scarf=("b83280", None)),
    dict(base="male-e", coat="c8152a", trousers="2a2a30", mittens="2b2b33", hat=("beanie", "3d6b4f", "2c4f3a", "f1ead8"), scarf=None, carry="skis"),
    dict(base="female-e", coat="27324a", trousers="5a2d2d", mittens="d9a441", hat=("antlers",), scarf=("d9a441", None)),
    dict(base="male-f", coat="9aa3ad", trousers="27324a", mittens="2b2b33", hat=("earmuffs", "2f5d8a"), scarf=("2f5d8a", "f1ead8")),
    dict(base="female-f", coat="e56b9a", trousers="33302e", mittens="f1ead8", hat=("beanie", "6c4f9c", "523b78", "f1ead8"), scarf=("f1ead8", None)),
    dict(base="male-g", coat="3a5a40", trousers="2a2a30", mittens="7a4a2a", hat=("nisselue",), scarf=("7a4a2a", None), carry="gift_bag"),
    dict(base="female-c", coat="f0c75e", trousers="27324a", mittens="2f5d8a", hat=("nisselue",), scarf=("2f5d8a", None)),
    dict(base="male-b", coat="5b7a99", trousers="2a2a30", mittens="2b2b33", hat=("beanie", "e07b39", "b85f27", "f1ead8"), scarf=("e07b39", None)),
    dict(base="female-a", coat="a23b3b", trousers="23262d", mittens="f1ead8", hat=("beanie", "f1ead8", "d9d0bb", "a23b3b"), scarf=("3d6b4f", "f1ead8")),
]


def passengers():
    manifest = []
    for index, look in enumerate(PASSENGERS):
        clear()
        rig, body, faces = load_character(look["base"])
        look = dict(look)
        look.setdefault("zip", darker(look["coat"], 0.7))
        dress(body, faces, look)
        hat = look.get("hat")
        head, torso = [], []
        trim(body, faces, 0.62 if hat and hat[0] in ("nisselue", "beanie") else None)
        if hat:
            if hat[0] == "nisselue":
                head += nisselue(lean=1.0 if index % 2 == 0 else -1.0)
            elif hat[0] == "beanie":
                head += beanie(hat[1], hat[2], hat[3])
            elif hat[0] == "earmuffs":
                head += earmuffs(hat[1])
            elif hat[0] == "antlers":
                head += antlers()
        if look.get("nose"):
            head += red_nose()
        if look.get("scarf"):
            torso += scarf(look["scarf"][0], look["scarf"][1], 1 if index % 2 == 0 else -1)
        carry = look.get("carry")
        right, left = [], []
        if carry == "skis":
            right += skis(hand=-1)
        elif carry == "gift_bag":
            left += gift_bag(hand=1)
        elif carry == "present":
            left += present(hand=1)
        bind(body, head, "head")
        bind(body, torso, "torso")
        bind(body, right, "arm-right")
        bind(body, left, "arm-left")
        rig.name = "rig"
        name = "passenger_%02d" % index
        export(name, [rig, body])
        top = max(v.co.z for v in body.data.vertices)
        manifest.append({"name": name, "carry": carry or "", "hold": "right" if carry == "skis" else ("left" if carry else ""),
                         "hold_angle": SKI_ANGLE if carry == "skis" else (BAG_ANGLE if carry else 0.0), "top": round(top, 3)})
    with open(MANIFEST, "w") as f:
        json.dump(manifest, f, indent=1)


def nisse():
    """The julenisse: red hat, white beard, red coat with fur trim, grey breeches. Built on the bearded Kenney man."""
    clear()
    rig, body, faces = load_character("male-b")
    trim(body, faces)
    look = dict(coat="c8152a", trousers="6f757d", mittens="3a3f47", hem="f4f1ea", boots="1d1b1b", zip="c8152a",
                head={"peach": "f7f5ef", "brown": "dcd8ce"})
    dress(body, faces, look)
    head = nisselue(size=1.04)
    head += red_nose("e8695d")
    for sx in (-1, 1):                                                                             # eyebrows
        head.append(box((0.1, 0.03, 0.035), (0.1 * sx, -0.17, 0.545), "f7f5ef", round_=0.01, rotation=(0, -0.25 * sx, 0)))
    torso = [box((0.3, 0.27, 0.045), (0, 0.03, 0.238), "1d1b1b", round_=0.01),                     # belt
             box((0.07, 0.03, 0.065), (0, -0.105, 0.238), "ffd23f", round_=0.008)]
    bind(body, head, "head")
    bind(body, torso, "torso")
    for bone, sx in (("arm-left", 1), ("arm-right", -1)):                                          # fur cuffs
        bind(body, [box((0.055, 0.19, 0.185), (0.235 * sx, -0.012, 0.287), "f4f1ea", round_=0.02)], bone)
    rig.name = "rig"
    export("nisse", [rig, body])


# --------------------------------------------------------------------------------------------- props

STEEL = "2b3138"
SNOW = "eef3fb"
SNOW_LOW = "b9c8e6"


def snow_cap(points, colour=SNOW):
    """Small heaps of snow: (x, y, z, radius, flatness)."""
    return [blob(r, (x, y, z), colour, "snow", scale=(1, 1, f), detail=2, flat=False, low=SNOW_LOW) for x, y, z, r, f in points]


def blob(radius, at, colour, material="matte", scale=(1, 1, 1), detail=2, shade=0.0, flat=True, low=None):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=radius, location=at)
    o = bpy.context.object
    o.scale = scale
    apply_all(o)
    if not flat:
        smooth(o, 80.0)
    return paint(o, colour, material, shade, low)


def shelter():
    """A Norwegian bus shelter at chibi scale: glass, bench, lit advert box, stop sign, snow on the roof.
    The open side faces -Y (the road). +X is the end the bus comes from. `people.gd` adds the name and the posters."""
    parts = []
    length, depth, height = 4.8, 1.8, 2.9
    x1, y1 = length / 2, depth / 2
    parts.append(box((length + 0.5, depth + 0.5, 0.9), (0, 0, -0.39), "8d949c", round_=0.03))                   # slab, deep for slopes
    parts.append(box((length + 0.56, depth + 0.56, 0.05), (0, 0, 0.065), "dfe6f0", "snow"))                     # trodden snow
    for x in (-x1, 0.0, x1):                                                                                   # posts
        parts.append(box((0.1, 0.1, height), (x, y1, height / 2), STEEL, "metal", round_=0.015))
    for x in (-x1, x1):
        parts.append(box((0.1, 0.1, height), (x, -y1, height / 2), STEEL, "metal", round_=0.015))
    for z in (0.28, 1.05, 2.55):                                                                               # rails at the back
        parts.append(box((length, 0.06, 0.07), (0, y1, z), STEEL, "metal"))
    parts.append(box((length - 0.1, 0.025, 2.27), (0, y1, 1.415), "bfe3f2", "glass"))                          # back glass
    parts.append(box((0.025, depth - 0.1, 2.27), (-x1, 0, 1.415), "bfe3f2", "glass"))                          # far end glass
    for z in (0.28, 2.55):
        parts.append(box((0.06, depth, 0.07), (-x1, 0, z), STEEL, "metal"))
    for i in range(14):                                                                                        # safety dots on the glass
        parts.append(box((0.12, 0.012, 0.12), (-2.05 + i * 0.315, y1 - 0.02, 1.5), "f4f6f8", rotation=(0, math.pi / 4, 0)))
    # Roof: a slab with a fascia for the stop name, and a thick layer of snow.
    parts.append(box((length + 0.5, depth + 0.55, 0.12), (0, -0.05, height + 0.06), STEEL, "metal", round_=0.02))
    parts.append(box((length + 0.5, 0.07, 0.42), (0, -y1 - 0.31, height + 0.05), "1d2a44", round_=0.012))       # fascia
    parts.append(box((length + 0.44, 0.02, 0.04), (0, -y1 - 0.35, height - 0.12), "ffd23f", "glow"))            # gold line
    parts.append(box((length + 0.3, depth + 0.3, 0.24), (0, 0.0, height + 0.23), SNOW, "snow", round_=0.11, segments=3, low=SNOW_LOW))
    parts += snow_cap([(-1.6, 0.2, height + 0.3, 0.75, 0.3), (0.5, -0.1, height + 0.31, 0.95, 0.27), (1.9, 0.3, height + 0.29, 0.6, 0.33),
                       (-0.5, 0.45, height + 0.3, 0.6, 0.3)])
    for i, y in enumerate((-0.95, -0.6, -0.3, 0.05, 0.3, 0.7, 0.95)):                                           # icicles on both ends
        drop = 0.18 + 0.16 * ((i * 7) % 4) / 3
        for x in (-x1 - 0.2, x1 + 0.2):
            parts.append(cyl(0.04, drop, (x, y, height - drop / 2), "e4f3ff", "snow", top=0.0, sides=6))
    parts.append(box((length - 0.5, 0.09, 0.05), (0, -y1 + 0.25, height - 0.03), "fff1cf", "glow"))            # light strip
    colours = ("ff4d4d", "ffd23f", "49d17d", "5aa9ff")
    for i in range(15):                                                                                        # fairy lights
        x = -2.3 + i * 0.33
        sag = 0.07 * math.sin(i * math.pi / 2.0) ** 2
        parts.append(ball(0.055, (x, -y1 - 0.36, height - 0.22 - sag), colours[i % 4], "glow", segments=6, rings=4))
    parts.append(tube([(-2.4 + i * 0.165, -y1 - 0.36, height - 0.17 - 0.07 * math.sin(i * math.pi / 4.0) ** 2) for i in range(30)], 0.012, "14201a", sides=4))
    # Bench.
    for y in (0.22, 0.46):
        parts.append(box((3.5, 0.2, 0.06), (-0.35, y, 0.52), "9a6a3c", round_=0.015))
    parts.append(box((3.5, 0.05, 0.2), (-0.35, 0.66, 0.95), "9a6a3c", round_=0.015))
    for x in (-1.9, -0.35, 1.2):
        parts.append(box((0.06, 0.5, 0.06), (x, 0.36, 0.46), STEEL, "metal"))
        parts.append(box((0.06, 0.06, 0.46), (x, 0.6, 0.23), STEEL, "metal"))
        parts.append(box((0.05, 0.05, 0.5), (x, 0.7, 0.75), STEEL, "metal"))
    # Advert box at the end the bus comes from. The posters are quads in Godot, just outside the white faces.
    parts.append(box((0.2, 1.36, 2.24), (x1, 0.12, 1.4), STEEL, "metal", round_=0.02))
    parts.append(box((0.215, 1.2, 1.9), (x1, 0.12, 1.42), "fff6e6", "glow"))
    parts.append(box((0.12, 0.5, 0.3), (x1, 0.12, 0.16), STEEL, "metal"))
    # Bin on the far post.
    parts.append(cyl(0.19, 0.5, (-x1 - 0.02, -y1 - 0.24, 0.95), "2c6e49", sides=10, round_=0.02))
    parts.append(cyl(0.2, 0.05, (-x1 - 0.02, -y1 - 0.24, 1.22), STEEL, "metal", sides=10))
    parts += snow_cap([(-x1 - 0.02, -y1 - 0.24, 1.25, 0.17, 0.45)])
    # Stop sign 512 on a pole, past the far end, facing the bus.
    px, py = -x1 - 0.75, -y1 + 0.1
    parts.append(cyl(0.045, 3.5, (px, py, 1.75), "9aa3ad", "metal", sides=8))
    parts.append(box((0.04, 0.72, 0.72), (px, py, 3.1), "1c5fb8", round_=0.01))
    for sx in (-1, 1):
        fx = px + sx * 0.024
        parts.append(box((0.012, 0.52, 0.52), (fx, py, 3.1), "f6f8fa"))
        parts.append(box((0.016, 0.38, 0.2), (fx + sx * 0.004, py, 3.11), "15171a", round_=0.0))                # bus pictogram
        for wy in (-0.11, 0.0, 0.11):
            parts.append(box((0.02, 0.085, 0.075), (fx + sx * 0.006, py + wy, 3.15), "f6f8fa"))
        for wy in (-0.11, 0.11):
            parts.append(cyl(0.04, 0.022, (fx + sx * 0.006, py + wy, 3.0), "15171a", sides=8, rotation=(0, math.pi / 2, 0)))
        parts.append(box((0.012, 0.72, 0.2), (fx, py, 2.58), "1d2a44"))                                         # name plate
        parts.append(box((0.012, 0.3, 0.3), (fx, py, 2.26), "ffd23f", "glow"))                                  # line badge
        parts.append(text("M1", 0.19, (fx + sx * 0.008, py, 2.255), (math.pi / 2, 0, sx * math.pi / 2), "15171a", depth=0.002))
    parts.append(box((0.075, 0.34, 0.48), (px, py, 1.55), "e9edf2"))                                            # timetable
    parts.append(box((0.05, 0.4, 0.54), (px, py, 1.55), STEEL, "metal"))
    for sx in (-1, 1):
        for row in range(5):
            parts.append(box((0.004, 0.26, 0.022), (px + sx * 0.039, py, 1.7 - row * 0.075), "6b7480"))
    parts += snow_cap([(px, py, 3.47, 0.2, 0.3), (px, py, 0.02, 0.3, 0.3)])
    export("shelter", [join(parts, "shelter")])


def cone():
    """A road cone, a little larger than life so it reads from the bus. Snow on the foot and on the tip."""
    parts = [box((0.66, 0.66, 0.07), (0, 0, 0.035), "1d1f23", round_=0.02),
             lathe([(0.27, 0.07), (0.27, 0.1), (0.215, 0.3), (0.16, 0.5), (0.115, 0.7), (0.075, 0.9), (0.06, 1.0), (0.04, 1.04), (0.0, 1.05)],
                   (0, 0, 0), "ff5a0a", "lit", sides=14),
             lathe([(0.212, 0.34), (0.168, 0.5), (0.16, 0.5), (0.207, 0.34)], (0, 0, 0), "ffffff", "lit", sides=14),
             lathe([(0.168, 0.34), (0.138, 0.5), (0.13, 0.5), (0.16, 0.34)], (0, 0, 0.26), "ffffff", "lit", sides=14)]
    parts[2] = lathe([(0.222, 0.3), (0.222, 0.31), (0.178, 0.47), (0.17, 0.47)], (0, 0, 0), "ffffff", "lit", sides=14)
    parts[3] = lathe([(0.15, 0.58), (0.15, 0.59), (0.118, 0.73), (0.11, 0.73)], (0, 0, 0), "ffffff", "lit", sides=14)
    parts += snow_cap([(0.0, 0.0, 1.035, 0.075, 0.6), (0.2, 0.18, 0.07, 0.16, 0.3), (-0.22, -0.12, 0.07, 0.13, 0.3)])
    export("cone", [join(parts, "cone")])


def snow():
    """A drift across the road, 3.5 m from the middle to the edge, like the touch area. Snow poles mark it."""
    parts = [blob(3.45, (0, 0, -0.1), SNOW, "snow", scale=(1.0, 0.94, 0.25), detail=3, flat=False, low=SNOW_LOW)]
    lumps = [(2.3, 1.2, 1.5, 0.42), (-2.2, -1.3, 1.6, 0.4), (-1.4, 2.3, 1.35, 0.42), (1.5, -2.4, 1.4, 0.4), (0.3, 0.4, 2.0, 0.46),
             (-2.9, 0.9, 0.95, 0.45), (2.9, -0.7, 1.0, 0.45), (0.4, 3.0, 0.8, 0.45), (-0.6, -3.0, 0.85, 0.45)]
    for x, y, r, f in lumps:
        parts.append(blob(r, (x, y, 0.0), SNOW, "snow", scale=(1, 1, f), detail=2, flat=False, low=SNOW_LOW))
    for i, (x, y, size, turn) in enumerate([(1.6, 0.3, 0.6, 0.4), (-1.0, -1.2, 0.5, 1.1), (-0.4, 1.7, 0.55, 2.0), (2.5, 1.9, 0.42, 0.2), (-2.6, -0.4, 0.46, 2.6)]):
        parts.append(box((size, size * 0.8, size * 0.7), (x, y, 0.82 - (x * x + y * y) * 0.05), "cfe4ff", "snow", round_=0.04,
                         rotation=(0.3 + i * 0.2, 0.25, turn)))                                                 # ice blocks
    for x, y, lean in ((-2.5, 1.9, 0.12), (2.6, -1.8, -0.1), (0.2, -0.3, 0.05)):                                # snow poles ("brøytestikker")
        pole = [cyl(0.05, 2.5, (0, 0, 1.25), "ff5a0a", "lit", sides=6),
                cyl(0.058, 0.22, (0, 0, 2.2), "ffffff", "glow", sides=6),
                cyl(0.058, 0.22, (0, 0, 1.85), "ffffff", "glow", sides=6)]
        for part in pole:
            move(part, rotation=(lean, lean * 0.6, 0))
            move(part, offset=(x, y, 0.1))
        parts += pole
    export("snow", [join(parts, "snow")])


def ramp():
    """A stunt ramp, 8 m wide, 9 m long and 1.7 m high. It rises towards +Y, the way the bus goes.
    Candy-cane chevrons on the deck, running lights along both edges, a gate of candy canes at the entry."""
    width, length, height = 8.0, 9.0, 1.7
    cell = 0.5

    def rise(y):
        t = (y + length / 2) / length
        return height * t ** 1.9 + 0.04

    bm = bmesh.new()
    layer = bm.loops.layers.color.new("Col")
    red, white = srgb("d3172e") + (1.0,), srgb("f7f4ee") + (1.0,)
    nx, ny = int(width / cell), int(length / cell)
    for i in range(nx):
        for j in range(ny):
            xa, xb = -width / 2 + i * cell, -width / 2 + (i + 1) * cell
            ya, yb = -length / 2 + j * cell, -length / 2 + (j + 1) * cell
            corner = {(0, 0): (xa, ya), (1, 0): (xb, ya), (1, 1): (xb, yb), (0, 1): (xa, yb)}
            # Chevrons point up the ramp. The cut of each cell follows the stripe.
            tris = [((0, 0), (1, 0), (0, 1)), ((1, 0), (1, 1), (0, 1))] if xa >= 0 else [((0, 0), (1, 0), (1, 1)), ((0, 0), (1, 1), (0, 1))]
            for tri in tris:
                pts = [corner[c] for c in tri]
                cx, cy = sum(p[0] for p in pts) / 3, sum(p[1] for p in pts) / 3
                band = int(math.floor((cy + abs(cx)) / 1.0)) % 2
                face = bm.faces.new([bm.verts.new((px, py, rise(py))) for px, py in pts])
                for loop in face.loops:
                    loop[layer] = linear(red[:3]) + (1.0,) if band == 0 else linear(white[:3]) + (1.0,)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("deck")
    bm.to_mesh(me)
    bm.free()
    deck = bpy.data.objects.new("deck", me)
    bpy.context.collection.objects.link(deck)
    for poly in me.polygons:
        if poly.normal.z < 0:
            poly.flip()
    me.materials.append(role("lit"))
    parts = [deck]
    # Side walls follow the curve of the deck.
    steps = 18
    for sx in (-1, 1):
        outline = [(-length / 2, 0.0)] + [(-length / 2 + length * k / steps, rise(-length / 2 + length * k / steps) + 0.02) for k in range(steps + 1)] + [(length / 2, 0.0)]
        wall = prism([(y, z) for y, z in outline], 0.16, (0, 0, 0), "8f0f20", "lit")
        move(wall, rotation=(0, 0, math.pi / 2))
        move(wall, offset=(sx * (width / 2 + 0.08), 0, 0))
        parts.append(wall)
        rail = tube([(sx * (width / 2 + 0.08), -length / 2 + length * k / steps, rise(-length / 2 + length * k / steps) + 0.1) for k in range(steps + 1)],
                    0.07, "f7f4ee", "lit", sides=6)
        parts.append(rail)
        for k in range(13):                                                                                    # running lights
            y = -length / 2 + 0.35 + (length - 0.7) * k / 12
            parts.append(paint(ball_raw(0.12, (sx * (width / 2 + 0.08), y, rise(y) + 0.24)), "ffd66b", "chase", phase=1.0 - k / 13.0))
    # The back: a wall with struts, so the ramp reads as built, not as a hill.
    parts.append(box((width + 0.32, 0.14, height), (0, length / 2 + 0.07, height / 2), "8f0f20", "lit"))
    for x in (-3.0, -1.0, 1.0, 3.0):
        parts.append(box((0.16, 0.2, height + 0.05), (x, length / 2 + 0.16, height / 2), "f7f4ee", "lit"))
    parts.append(box((width + 0.4, 0.22, 0.14), (0, length / 2 + 0.07, height + 0.1), "f7f4ee", "lit", round_=0.03))
    parts.append(box((width + 0.3, 0.3, 0.05), (0, -length / 2 - 0.05, 0.03), "ffd23f", "lit"))                 # entry strip
    # A gate at the entry: two candy canes with a star.
    for sx in (-1, 1):
        x = sx * (width / 2 + 0.08)
        y = -length / 2 + 0.1
        cane = [(x, y, 0.0), (x, y, 2.5), (x - sx * 0.08, y, 2.8), (x - sx * 0.3, y, 3.0), (x - sx * 0.55, y, 2.96), (x - sx * 0.7, y, 2.75)]
        for k in range(12):                                                                                    # stripes: short pieces along the cane
            a, b = k / 12.0, (k + 1) / 12.0
            piece = [point_on(cane, a + (b - a) * q / 3.0) for q in range(4)]
            parts.append(tube(piece, 0.13, "d3172e" if k % 2 == 0 else "f7f4ee", "lit", sides=8, cap=k in (0, 11)))
        parts.append(paint(ball_raw(0.2, (x, y, 3.25)), "ffd66b", "chase", phase=0.5 if sx > 0 else 1.0))
    parts += snow_cap([(-3.2, -4.1, 0.05, 0.5, 0.3), (3.4, -3.9, 0.05, 0.45, 0.3), (4.3, 1.0, 0.0, 0.6, 0.35), (-4.3, 2.4, 0.0, 0.7, 0.35),
                       (4.3, 3.6, 0.0, 0.8, 0.4), (-4.3, -1.5, 0.0, 0.5, 0.35)])
    export("ramp", [join(parts, "ramp")])


def ball_raw(radius, at, segments=8, rings=5):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=at)
    o = bpy.context.object
    apply_all(o)
    smooth(o, 80.0)
    return o


def point_on(path, t):
    """Point at share `t` of a polyline, by length."""
    pts = [Vector(p) for p in path]
    lengths = [(b - a).length for a, b in zip(pts, pts[1:])]
    want = max(0.0, min(1.0, t)) * sum(lengths)
    for a, b, l in zip(pts, pts[1:], lengths):
        if want <= l or b is pts[-1]:
            return tuple(a + (b - a) * (want / l if l else 0.0))
        want -= l


def coffee():
    """Turbo: a paper cup of coffee with steam. It floats and turns, so it is round and reads from every side."""
    parts = [lathe([(0.0, 0.0), (0.4, 0.0), (0.42, 0.03), (0.56, 1.2), (0.52, 1.2), (0.0, 1.18)], (0, 0, 0), "f6efe2", "power", sides=18),
             lathe([(0.452, 0.3), (0.468, 0.3), (0.535, 0.88), (0.519, 0.88)], (0, 0, 0), "c8152a", "power", sides=18),      # sleeve
             lathe([(0.474, 0.5), (0.482, 0.5), (0.503, 0.68), (0.495, 0.68)], (0, 0, 0), "f6efe2", "power", sides=18),      # band on the sleeve
             lathe([(0.585, 1.17), (0.61, 1.19), (0.61, 1.25), (0.57, 1.29), (0.5, 1.33), (0.0, 1.33)], (0, 0, 0), "3b2416", "power", sides=18),
             box((0.2, 0.09, 0.04), (0, -0.33, 1.345), "1d120b", "power", round_=0.015)]                                    # sip hole
    for i, (x, y, tall) in enumerate(((-0.2, 0.05, 0.75), (0.08, -0.12, 0.95), (0.25, 0.12, 0.65))):                      # steam
        path = [(x + 0.09 * math.sin(k * 1.3 + i * 2.0), y + 0.06 * math.cos(k * 1.1 + i), 1.42 + tall * k / 7.0) for k in range(8)]
        radii = [0.035 + 0.06 * math.sin(math.pi * k / 7.0) for k in range(8)]
        parts.append(tube(path, radii, "ffffff", "steam", sides=6))
    export("coffee", [join(parts, "coffee")])


def clock():
    """Five more seconds: an alarm clock with two bells. The face is on both sides."""
    green, face, dark, gold = "22b565", "fbfdf9", "15171a", "ffd23f"
    parts = [cyl(0.86, 0.36, (0, 0, 0), green, "power", sides=24, rotation=(math.pi / 2, 0, 0), round_=0.06)]
    for sy in (-1, 1):
        parts.append(cyl(0.7, 0.03, (0, sy * 0.185, 0), face, "power", sides=24, rotation=(math.pi / 2, 0, 0)))
        for k in range(12):
            a = k * math.pi / 6
            long_ = 0.16 if k % 3 == 0 else 0.09
            parts.append(box((0.05 if k % 3 == 0 else 0.035, 0.02, long_), (0.59 * math.sin(a) if long_ > 0.1 else 0.61 * math.sin(a), sy * 0.2, (0.59 if long_ > 0.1 else 0.61) * math.cos(a)),
                             dark, "power", rotation=(0, a, 0)))
        parts.append(box((0.085, 0.025, 0.5), (0.0, sy * 0.205, 0.2), dark, "power", round_=0.01))                    # minute hand at 12
        parts.append(box((0.085, 0.025, 0.36), (-sy * 0.125, sy * 0.205, 0.125), dark, "power", round_=0.01, rotation=(0, -sy * math.pi / 4, 0)))
        parts.append(cyl(0.07, 0.04, (0, sy * 0.21, 0), "e0352b", "power", sides=10, rotation=(math.pi / 2, 0, 0)))
    for sx in (-1, 1):
        parts.append(lathe([(0.0, 0.0), (0.3, 0.0), (0.29, 0.1), (0.22, 0.21), (0.1, 0.27), (0.0, 0.28)], (0, 0, 0), gold, "power", sides=12))
        move(parts[-1], rotation=(0, sx * 0.62, 0))
        move(parts[-1], offset=(sx * 0.52, 0, 0.72))
        parts.append(cyl(0.07, 0.3, (sx * 0.5, 0, -0.9), green, "power", sides=8, rotation=(0, sx * 0.5, 0)))             # feet
    parts.append(cyl(0.04, 0.3, (0, 0, 0.98), dark, "power", sides=6))
    parts.append(box((0.5, 0.07, 0.07), (0, 0, 1.13), dark, "power", round_=0.02))
    export("clock", [join(parts, "clock")])


def double():
    """Double points: a Christmas star with facets, and "x2" on both sides."""
    bm = bmesh.new()
    rim = []
    for i in range(10):
        r, a = (1.2 if i % 2 == 0 else 0.52), math.pi / 2 + i * math.pi / 5
        rim.append(bm.verts.new((r * math.cos(a), 0.0, r * math.sin(a))))
    for sy in (-1, 1):
        hub = bm.verts.new((0.0, sy * 0.34, 0.0))
        for i in range(10):
            a, b = rim[i], rim[(i + 1) % 10]
            bm.faces.new((hub, a, b) if sy < 0 else (hub, b, a))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("star")
    bm.to_mesh(me)
    bm.free()
    star = bpy.data.objects.new("star", me)
    bpy.context.collection.objects.link(star)
    # Two tones of gold on the facets, like a paper star with a lamp in it.
    layer = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        tone = srgb("ffd23f") if poly.index % 2 == 0 else srgb("ffb81f")
        for l in poly.loop_indices:
            layer.data[l].color_srgb = tone + (1.0,)
    me.materials.append(role("power"))
    parts = [star]
    for sy in (-1, 1):
        parts.append(cyl(0.44, 0.06, (0, sy * 0.3, 0), "c8152a", "power", sides=20, rotation=(math.pi / 2, 0, 0)))
        parts.append(text("x2", 0.5, (0, sy * 0.34, -0.02), (math.pi / 2, 0, 0 if sy < 0 else math.pi), "fffaf0", "power", depth=0.015))
    export("double", [join(parts, "double")])


BUILDERS = {"passengers": passengers, "nisse": nisse, "shelter": shelter, "cone": cone, "snow": snow, "ramp": ramp,
            "coffee": coffee, "clock": clock, "double": double}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(OUT, exist_ok=True)
    for name, build in BUILDERS.items():
        if not args or name in args:
            clear()
            build()
            print("BUILT", name)
