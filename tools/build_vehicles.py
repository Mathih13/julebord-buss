"""Builds the player buses and the cars. Run from the repo root:

    Blender --background --factory-startup --python tools/build_vehicles.py [-- options]

Options (after the `--`):
    --only=bus,car_blue     Build only these files.
    --preview=<dir>         Also render a PNG of each built model, for a quick look.

Blender +Y becomes Godot forward (-Z). Sizes are metres. The body sizes match the collision boxes in
`game/bus.gd`. Mirrors and light effects reach a little outside the body.

How a vehicle is put together:
- Every part goes to a named node: `body`, `glass`, `interior`, `glow`, `wheel_*`. A node becomes one
  mesh in the GLB, so one vehicle costs few draw calls.
- Colours with a class prefix (`P` paint, `T` trim, `I` interior, `X` fairy lights) are baked to
  vertex colours on one shared material per class (`v_paint`, `v_trim`, `v_interior`, `v_lights`).
- `game/vehicle_fx.gd` finds the materials and the wheel nodes by name. Keep the names in step.
"""
import math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector

OUT = os.environ.get("VEHICLES_OUT", "game/assets/models")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("--only=")), None)
PREVIEW = next((a.split("=", 1)[1] for a in ARGS if a.startswith("--preview=")), None)

FLEET = "Agder Kaos Trafikk"
NODE = "body"
ORIGINS = {}  # Node name -> origin. Wheels turn around their own centre.


# ---------------------------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------------------------

def lin(colour):
    rgb = [int(colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]


def mat(name, colour, rough=0.5, metal=0.0, emit=0.0, alpha=1.0, glow=None, two_sided=False):
    """A plain material. It keeps its name in the GLB."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = lin(colour) + [1.0]
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Emission Color"].default_value = lin(glow or colour) + [1.0]
    p.inputs["Emission Strength"].default_value = emit
    p.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        m.surface_render_method = "BLENDED"
    m.use_backface_culling = not two_sided
    return m


def shared(name, rough, metal=0.0, emit=0.0, blend=False):
    """A material that takes its colour from the vertex colours."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    tree = m.node_tree
    p = tree.nodes["Principled BSDF"]
    attr = tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    tree.links.new(attr.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if emit:
        tree.links.new(attr.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = emit
    if blend:
        tree.links.new(attr.outputs["Alpha"], p.inputs["Alpha"])
        m.surface_render_method = "BLENDED"
    m.use_backface_culling = not blend
    return m


CLASSES = {  # prefix -> (shared material, roughness, metallic, emission)
    "P": ("v_paint", 0.32, 0.0, 0.0),
    "T": ("v_trim", 0.7, 0.0, 0.0),
    "I": ("v_interior", 0.85, 0.0, 0.0),
    "X": ("v_lights", 0.4, 0.0, 3.0),
}


def tint(cls, colour, alpha=1.0):
    """A colour of a class. The export bakes it to vertex colours on the shared material of the class."""
    name = "%s_%s_%02d" % (cls, colour, round(alpha * 99))
    m = bpy.data.materials.get(name)
    if m:
        return m
    target, rough, metal, emit = CLASSES[cls]
    m = mat(name, colour, rough, metal, emit)
    m["vc"] = lin(colour) + [alpha]
    m["target"] = target
    shared(target, rough, metal, emit)
    return m


def P(colour): return tint("P", colour)
def T(colour): return tint("T", colour)
def I(colour, lamp=False): return tint("I", colour, 0.0 if lamp else 1.0)  # Alpha 0 marks a lamp for the shader.
def X(colour, phase=0): return tint("X", colour, phase / 4.0)  # Alpha is the twinkle group. 0 is steady.


def lamp(name, colour, emit):
    return mat(name, colour, rough=0.25, emit=emit)


# ---------------------------------------------------------------------------------------------
# Mesh helpers
# ---------------------------------------------------------------------------------------------

def into(node):
    global NODE
    NODE = node


def shade(me, angle=35.0):
    """Smooth faces, with sharp edges where the faces meet at more than `angle` degrees."""
    bm = bmesh.new()
    bm.from_mesh(me)
    limit = math.radians(angle)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        faces = e.link_faces
        e.smooth = len(faces) == 2 and faces[0].normal.angle(faces[1].normal, 0.0) < limit
    bm.to_mesh(me)
    bm.free()


def make(bm, materials, smooth=35.0, node=None, name="part"):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in materials if isinstance(materials, (list, tuple)) else [materials]:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob["node"] = node or NODE
    if smooth:
        shade(me, smooth)
    return ob


def place(bm, at=(0, 0, 0), rot=(0, 0, 0)):
    m = Matrix.Translation(Vector(at))
    for angle, axis in ((rot[2], "Z"), (rot[1], "Y"), (rot[0], "X")):
        if angle:
            m = m @ Matrix.Rotation(angle, 4, axis)
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)


def box(size, at, material, bevel=0.0, rot=(0, 0, 0), seg=2, **kw):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=seg, profile=0.5, affect="EDGES")
    place(bm, at, rot)
    return make(bm, material, **kw)


AXIS = {"x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(-math.pi / 2, 4, "X"), "z": Matrix.Identity(4)}


def cyl(radius, depth, at, material, axis="z", top=None, n=12, rot=(0, 0, 0), caps=True, **kw):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=n, radius1=radius,
                          radius2=radius if top is None else top, depth=depth)
    bmesh.ops.transform(bm, matrix=AXIS[axis], verts=bm.verts)
    place(bm, at, rot)
    return make(bm, material, **kw)


def ball(radius, at, material, scale=(1, 1, 1), u=10, v=6, rot=(0, 0, 0), **kw):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    place(bm, at, rot)
    return make(bm, material, **kw)


def rrect(u0, u1, v0, v1, r=0.0, n=3):
    """Corner points of a rounded rectangle."""
    if r <= 0.0:
        return [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    out = []
    for cu, cv, start in ((u1 - r, v0 + r, -90), (u1 - r, v1 - r, 0), (u0 + r, v1 - r, 90), (u0 + r, v0 + r, 180)):
        for k in range(n + 1):
            a = math.radians(start + 90.0 * k / n)
            out.append((cu + r * math.cos(a), cv + r * math.sin(a)))
    return out


def prism(poly, axis, lo, hi, material, **kw):
    """Extrudes a 2D outline along an axis. On 'x' the outline is (y, z), on 'y' (x, z), on 'z' (x, y)."""
    def point(u, v, w):
        return {"x": (w, u, v), "y": (u, w, v), "z": (u, v, w)}[axis]
    bm = bmesh.new()
    a = [bm.verts.new(point(u, v, lo)) for u, v in poly]
    b = [bm.verts.new(point(u, v, hi)) for u, v in poly]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(len(poly)):
        j = (i + 1) % len(poly)
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return make(bm, material, **kw)


def tube(path, radius, material, n=5, closed=False, **kw):
    """A pipe along a list of points."""
    pts = [Vector(p) for p in path]
    bm = bmesh.new()
    rings = []
    up = Vector((0, 0, 1))
    for i, p in enumerate(pts):
        a = pts[i - 1] if i > 0 else (pts[-1] if closed else p)
        b = pts[i + 1] if i < len(pts) - 1 else (pts[0] if closed else p)
        d = (b - a).normalized()
        side = d.cross(up)
        if side.length < 1e-4:
            side = d.cross(Vector((1, 0, 0)))
        side.normalize()
        top = side.cross(d)
        rings.append([bm.verts.new(p + (side * math.cos(t) + top * math.sin(t)) * radius)
                      for t in (math.tau * k / n for k in range(n))])
    for i in range(len(rings) if closed else len(rings) - 1):
        r0, r1 = rings[i], rings[(i + 1) % len(rings)]
        for k in range(n):
            bm.faces.new((r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]))
    if not closed:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return make(bm, material, **kw)


def lathe(profile, pick, n=20, at=(0, 0, 0), flip=False, **kw):
    """Turns a profile [(offset along the axle, radius)] around the X axis. `pick(strip, sector)` gives the
    material of a face. `flip` mirrors the part for the other side of the vehicle."""
    bm = bmesh.new()
    mats = []
    rings = []
    for a, r in profile:
        a = -a if flip else a
        if r <= 1e-6:
            rings.append([bm.verts.new((a, 0, 0))])
        else:
            rings.append([bm.verts.new((a, r * math.cos(t), r * math.sin(t))) for t in (math.tau * k / n for k in range(n))])
    for s in range(len(rings) - 1):
        r0, r1 = rings[s], rings[s + 1]
        for k in range(n):
            m = pick(s, k)
            if m not in mats:
                mats.append(m)
            k1 = (k + 1) % n
            if len(r0) == 1 and len(r1) == 1:
                continue
            if len(r0) == 1:
                f = bm.faces.new((r0[0], r1[k], r1[k1]))
            elif len(r1) == 1:
                f = bm.faces.new((r0[k], r1[0], r0[k1]))
            else:
                f = bm.faces.new((r0[k], r1[k], r1[k1], r0[k1]))
            f.material_index = mats.index(m)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    place(bm, at)
    return make(bm, mats, **kw)


FONT = None


def text(body, size, at, rot, material, shear=0.0, bold=0.0, align="CENTER", **kw):
    """Flat lettering, a few millimetres off the panel behind it."""
    global FONT
    curve = bpy.data.curves.new("text", "FONT")
    curve.body = body
    curve.size = size
    curve.align_x = align
    curve.align_y = "CENTER"
    curve.resolution_u = 3
    curve.shear = shear
    curve.offset = bold
    if FONT is None:
        path = os.path.join(bpy.utils.system_resource("DATAFILES"), "fonts", "Inter.woff2")
        FONT = bpy.data.fonts.load(path) if os.path.exists(path) else False
    if FONT:
        curve.font = FONT
    holder = bpy.data.objects.new("text", curve)
    bpy.context.scene.collection.objects.link(holder)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(holder.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(holder)
    bpy.data.curves.remove(curve)
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    place(bm, at, rot)
    return make(bm, material, smooth=0, **kw)


def boolean(target, cutters, operation="DIFFERENCE"):
    """Cuts with the exact solver. Cut faces take the material of the cutter."""
    cutters = cutters if isinstance(cutters, (list, tuple)) else [cutters]
    for c in cutters:
        mod = target.modifiers.new("cut", "BOOLEAN")
        mod.operation = operation
        mod.solver = "EXACT"
        mod.material_mode = "TRANSFER"
        mod.object = c
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(target.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    old = target.data
    target.modifiers.clear()
    target.data = me
    bpy.data.meshes.remove(old)
    for c in cutters:
        bpy.data.objects.remove(c)
    shade(me)
    return target


def drop_faces(ob, material):
    """Removes the faces that carry a material. Used to keep only the skin of a cut."""
    me = ob.data
    index = [i for i, m in enumerate(me.materials) if m == material]
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in index], context="FACES")
    bm.to_mesh(me)
    bm.free()


# ---------------------------------------------------------------------------------------------
# Lofted bodies
# ---------------------------------------------------------------------------------------------

def loft(halves, H, zone, bow_front=0.0, bow_rear=0.0):
    """A closed body from half cross-sections, rear to front. A half runs on the right side from the
    bottom centre to the top centre. Its first and last `H` strips are the flat bottom and the top.
    `zone(part, i, j)` gives the material: part is 'side', 'rear' or 'front', j counts strips from the
    bottom centre. On an end, i is the column across the face."""
    n = len(halves[0])
    K = n - 1 - 2 * H
    bm = bmesh.new()
    mats = []

    def slot(m):
        if m not in mats:
            mats.append(m)
        return mats.index(m)

    rings = []
    for half in halves:
        right = [bm.verts.new(p) for p in half]
        left = [right[0]] + [bm.verts.new((-p[0], p[1], p[2])) for p in half[1:-1]] + [right[-1]]
        rings.append((right, left))
    for i in range(len(rings) - 1):
        (r0, l0), (r1, l1) = rings[i], rings[i + 1]
        for j in range(n - 1):
            m = slot(zone("side", i, j))
            bm.faces.new((r0[j], r0[j + 1], r1[j + 1], r1[j])).material_index = m
            bm.faces.new((l0[j + 1], l0[j], l1[j], l1[j + 1])).material_index = m

    def cap(ring, part, bow):
        right, left = ring
        edge = right[H].co.x
        u = [(edge - right[H - m].co.x) / (2 * edge) for m in range(H + 1)]
        u += [1 - t for t in u[-2::-1]]
        bulge = [bow * (1 - (2 * t - 1) ** 2) for t in u]
        bottom = [right[H - m] for m in range(H + 1)] + [left[m] for m in range(1, H + 1)]
        top = [right[H + K + m] for m in range(H + 1)] + [left[n - 1 - m] for m in range(1, H + 1)]
        for row in (bottom, top):
            for m in range(1, 2 * H):
                row[m].co.y += bulge[m]
        rows = [bottom]
        for k in range(1, K):
            a, b = right[H + k].co, left[H + k].co
            rows.append([right[H + k]] + [bm.verts.new((a.x + (b.x - a.x) * u[m], a.y + bulge[m], a.z))
                                           for m in range(1, 2 * H)] + [left[H + k]])
        rows.append(top)
        for k in range(K):
            for m in range(2 * H):
                f = bm.faces.new((rows[k][m], rows[k][m + 1], rows[k + 1][m + 1], rows[k + 1][m]))
                f.material_index = slot(zone(part, m, H + k))

    cap(rings[0], "rear", -bow_rear)
    cap(rings[-1], "front", bow_front)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm, mats


BUS_ZONES = 4  # Number of strips in the bottom arc and its skirt.


def bus_zone_names(H):
    return ["under"] * H + ["skirt"] * BUS_ZONES + ["lower", "stripe", "band", "cant"] + ["roofedge"] * 5 + ["roof"] * H


def bus_halves(p, inset=0.0, floor=None):
    """Cross-sections of a bus body. `inset` shrinks it, for the inner wall and the glass."""
    hw, zr = p["hw"] - inset, p["zr"] - inset
    zb = p["zb"] if floor is None else floor
    yr, yf = p["yr"] + inset, p["yf"] - inset
    Rf, Rr = max(p["Rf"] - inset, 0.05), max(p["Rr"] - inset, 0.05)
    rb, rr = max(p["rb"] - inset, 0.02), max(p["rr"] - inset, 0.05)
    L, H = p["levels"], p["H"]

    def lean(z):
        return hw - p["tumble"] * max(0.0, (z - L["sill"]) / (L["cant"] - L["sill"]))

    prof = [((hw - rb) * q / H, zb) for q in range(H + 1)]
    prof += [(hw - rb + rb * math.sin(math.radians(a)), zb + rb - rb * math.cos(math.radians(a))) for a in (30, 60, 90)]
    prof += [(lean(L[k]), L[k]) for k in ("skirt", "stripe", "sill", "wtop", "cant")]
    top = lean(L["cant"])
    prof += [(top - rr + rr * math.cos(math.radians(a)), L["cant"] + (zr - L["cant"]) * math.sin(math.radians(a)))
             for a in (18, 36, 54, 72, 90)]
    prof += [((top - rr) * (1 - q / H), zr + p["crown"] * math.sin(math.pi / 2 * q / H)) for q in range(1, H + 1)]

    steps = 6
    stations = []  # (y, width scale, roof drop, front rake weight, rear rake weight)
    for k in range(steps + 1):
        a = math.pi / 2 * k / steps
        stations.append((yr + Rr * (1 - math.cos(a)), (hw - Rr + Rr * math.sin(a)) / hw, p["rollr"] * (1 - math.sin(a)), 0.0, 1.0))
    stations.append((yr + Rr + p["fade"], 1.0, 0.0, 0.0, 0.0))
    for y in p.get("extra", []):
        stations.append((y, 1.0, 0.0, 0.0, 0.0))
    stations.append((yf - Rf - p["fade"], 1.0, 0.0, 0.0, 0.0))
    for k in range(steps + 1):
        a = math.pi / 2 * k / steps
        stations.append((yf - Rf + Rf * math.sin(a), (hw - Rf + Rf * math.cos(a)) / hw, p["rollf"] * (1 - math.cos(a)), 1.0, 0.0))

    z0 = L["cant"]
    halves = []
    for y, sx, drop, wf, wr in stations:
        half = []
        for x, z in prof:
            t = min(max((z - p["rake_z"]) / (zr - p["rake_z"]), 0.0), 1.0)
            zz = z if z <= z0 else z0 + (z - z0) * (zr - drop - z0) / (zr - z0)
            half.append(Vector((x * sx, y - p["rakef"] * t * wf + p["raker"] * t * wr, zz)))
        halves.append(half)
    return halves


class Hull:
    """Answers where the skin of a bus body is, so parts can sit on it."""

    def __init__(self, p):
        self.p = p

    def side(self, z):
        p, L = self.p, self.p["levels"]
        return p["hw"] - p["tumble"] * min(max((z - L["sill"]) / (L["cant"] - L["sill"]), 0.0), 1.0)

    def _end(self, x, z, y_end, bow, rake, radius):
        p = self.p
        edge = p["hw"] - radius
        t = min(max((z - p["rake_z"]) / (p["zr"] - p["rake_z"]), 0.0), 1.0)
        u = min(abs(x) / edge, 1.0)
        y = y_end + bow * (1 - u * u) - rake * t
        yaw = math.atan2(-2 * bow * u / edge * (1 if x >= 0 else -1), 1.0)  # Turn of the face normal from straight ahead.
        tilt = math.atan2(rake, p["zr"] - p["rake_z"]) if p["rake_z"] < z < p["zr"] else 0.0
        return y, yaw, tilt

    def front(self, x, z):
        p = self.p
        return self._end(x, z, p["yf"], p["bowf"], p["rakef"], p["Rf"])

    def rear(self, x, z):
        p = self.p
        y, yaw, tilt = self._end(x, z, -p["yr"], p["bowr"], p["raker"], p["Rr"])
        return -y, -yaw, tilt


# ---------------------------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------------------------

def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.cameras, bpy.data.lights):
        for item in list(block):
            block.remove(item)
    ORIGINS.clear()
    into("body")


def bake(me):
    """Writes class colours to vertex colours. Returns True when the mesh has vertex colours."""
    has = "Col" in me.color_attributes
    classed = [m for m in me.materials if m and "vc" in m]
    if not has and not classed:
        return False
    if not has:
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        attr.data.foreach_set("color", [1.0] * 4 * len(me.loops))
    attr = me.color_attributes["Col"]
    for poly in me.polygons:
        m = me.materials[poly.material_index]
        if m and "vc" in m:
            for li in poly.loop_indices:
                attr.data[li].color = m["vc"]
    for i, m in enumerate(me.materials):
        if m and "vc" in m:
            me.materials[i] = bpy.data.materials[m["target"]]
    return True


def join(obs, name):
    coloured = [bake(ob.data) for ob in obs]
    if any(coloured):
        for ob, done in zip(obs, coloured):
            if not done:
                attr = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
                attr.data.foreach_set("color", [1.0] * 4 * len(ob.data.loops))
    bm = bmesh.new()
    mats = []
    for ob in obs:
        start = len(bm.faces)
        bm.from_mesh(ob.data)
        bm.faces.ensure_lookup_table()
        remap = []
        for m in ob.data.materials:
            if m not in mats:
                mats.append(m)
            remap.append(mats.index(m))
        for f in bm.faces[start:]:
            f.material_index = remap[f.material_index]
    origin = Vector(ORIGINS.get(name, (0, 0, 0)))
    bmesh.ops.translate(bm, vec=-origin, verts=bm.verts)
    for ob in obs:
        me = ob.data
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
    ob = make(bm, mats, smooth=0, node=name, name=name)
    ob.location = origin
    return ob


def export(name):
    groups = {}
    for ob in list(bpy.context.scene.collection.objects):
        groups.setdefault(ob["node"], []).append(ob)
    report = []
    for node in sorted(groups):
        ob = join(groups[node], node)
        ob.data.calc_loop_triangles()
        report.append("%s %d" % (node, len(ob.data.loop_triangles)))
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_apply=True, export_yup=True)
    lo, hi = [min(v[i] for ob in bpy.data.objects for v in ob.bound_box) for i in range(3)], None
    for node in ("body", "glass"):
        ob = bpy.data.objects.get(node)
        if ob:
            box_ = [ob.matrix_world @ Vector(v) for v in ob.bound_box]
            report.append("%s x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (node, min(v.x for v in box_), max(v.x for v in box_),
                          min(v.y for v in box_), max(v.y for v in box_), min(v.z for v in box_), max(v.z for v in box_)))
    print("BUILT", name, "|", ", ".join(report))
    if PREVIEW:
        preview(name)


def preview(name):
    """Renders the model from the select-screen side and from the chase-camera side."""
    scene = bpy.context.scene
    size = max(max(ob.dimensions) for ob in bpy.data.objects if ob.name == "body")
    floor = bpy.data.meshes.new("floor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60)
    bm.to_mesh(floor)
    bm.free()
    floor.materials.append(mat("preview_floor", "2a3040", rough=0.6))
    extra = [bpy.data.objects.new("floor", floor)]
    for kind, energy, rot in (("SUN", 2.5, (0.9, 0.2, 0.6)), ("SUN", 1.0, (1.1, 0.0, -2.2))):
        light = bpy.data.lights.new("light", kind)
        light.energy = energy
        ob = bpy.data.objects.new("light", light)
        ob.rotation_euler = rot
        extra.append(ob)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 35
    extra.append(cam)
    for ob in extra:
        scene.collection.objects.link(ob)
    scene.camera = cam
    if not scene.world:
        scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.13, 0.22, 1)
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1400, 800
    views = {"front": (-0.75, 0.62, 0.3), "rear": (0.35, -0.9, 0.55), "side": (1.0, 0.05, 0.12), "face": (-0.25, 1.0, 0.18)}
    for view, d in views.items():
        dist = size * 1.25 + 2.0
        at = Vector(d).normalized() * dist
        target = Vector((0, 0, 1.3))
        cam.location = target + at
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(PREVIEW, "%s_%s.png" % (name, view))
        bpy.ops.render.render(write_still=True)
    for ob in extra:
        bpy.data.objects.remove(ob)


# ---------------------------------------------------------------------------------------------
# Parts shared by all vehicles
# ---------------------------------------------------------------------------------------------

TYRE, RIM, RIM_DARK, HUB = "17181b", "aeb4bb", "3a3e45", "7d848d"


def wheel(name, x, y, radius, width, style="bus"):
    """A wheel node. The outer face points away from the centre line. Without a name it joins the body."""
    if name:
        into(name)
        ORIGINS[name] = (x, y, radius)
    flip = x < 0
    r, w = radius, width / 2
    tyre, dark, hub = T(TYRE), T(RIM_DARK), T(HUB)
    rim = mat("v_chrome", RIM, rough=0.28, metal=0.9) if style == "bus" else T("b4bac2")
    if style == "bus":
        profile = [(-w, r * 0.62), (-w, r * 0.9), (-w * 0.75, r), (w * 0.75, r), (w, r * 0.9), (w, r * 0.62),
                   (w * 0.82, r * 0.6), (w * 0.3, r * 0.56), (w * 0.25, r * 0.3), (w * 0.9, r * 0.26), (w * 1.05, r * 0.16), (w * 1.05, 0)]
        kinds = ["tyre", "tyre", "tyre", "tyre", "tyre", "rim", "rim", "dish", "hub", "hub", "hub"]
        n = 20
    else:
        profile = [(-w, r * 0.6), (-w, r * 0.88), (-w * 0.7, r), (w * 0.7, r), (w, r * 0.88), (w, r * 0.66),
                   (w * 0.85, r * 0.64), (w * 0.55, r * 0.6), (w * 0.7, r * 0.2), (w * 0.8, 0)]
        kinds = ["tyre", "tyre", "tyre", "tyre", "tyre", "rim", "rim", "spoke", "hub"]
        n = 20

    def pick(strip, sector):
        kind = kinds[strip]
        if kind == "tyre":
            return tyre
        if kind == "dish":  # Hand holes in the disc, so the turn of the wheel shows.
            return dark if sector % 4 < 2 else rim
        if kind == "spoke":  # Five spokes.
            return rim if sector % 4 < 2 else dark
        if kind == "hub":
            return hub if style == "bus" else rim
        return rim

    lathe(profile, pick, n=n, at=(x, y, radius), flip=flip, smooth=40.0)
    if style == "bus":  # Wheel nuts.
        side = -1 if flip else 1
        for k in range(8):
            a = math.tau * k / 8
            cyl(0.022, 0.03, (x + side * w * 0.3, y + r * 0.43 * math.cos(a), radius + r * 0.43 * math.sin(a)), hub, axis="x", n=6)
    into("body")


def bulbs(path, spacing, colours=("ff2a1a", "ffc21a", "2fd14a", "3b8bff"), size=0.045, start=0):
    """A string of fairy lights along a path: a wire and one bulb every `spacing` metres."""
    pts = [Vector(p) for p in path]
    tube(pts, 0.008, T("10140f"), n=3)
    carried, count = spacing * 0.5, start
    for a, b in zip(pts, pts[1:]):
        length = (b - a).length
        while carried <= length:
            at = a.lerp(b, carried / length)
            ball(size, at + Vector((0, 0, -size * 0.6)), X(colours[count % len(colours)], 1 + count % 4), scale=(1, 1, 1.3), u=6, v=4)
            count += 1
            carried += spacing
        carried -= length
    return count


def wreath(at, rot, radius=0.3):
    """A Christmas wreath with a red bow. It lies in the XZ plane before `rot`."""
    green, dark, red, gold = T("1f6b33"), T("154a25"), T("d3172e"), X("ffc21a", 0)
    parts = []
    n = 14
    for k in range(n):
        a = math.tau * k / n
        centre = Vector((radius * math.cos(a), 0, radius * math.sin(a)))
        parts.append(ball(radius * 0.34, centre, green if k % 2 else dark, scale=(1, 0.8, 1), u=6, v=4, rot=(0, -a, 0)))
    for k in range(5):
        a = math.tau * (k + 0.5) / 5 + 0.4
        parts.append(ball(radius * 0.11, (radius * math.cos(a), -radius * 0.24, radius * math.sin(a)), gold, u=6, v=4))
    for side in (-1, 1):
        parts.append(box((radius * 0.55, radius * 0.16, radius * 0.34), (side * radius * 0.3, -radius * 0.3, -radius * 0.98), red,
                         bevel=radius * 0.06, rot=(0, side * 0.35, 0), seg=1))
        parts.append(box((radius * 0.16, radius * 0.1, radius * 0.6), (side * radius * 0.16, -radius * 0.3, -radius * 1.3), red,
                         rot=(0, -side * 0.3, 0)))
    parts.append(ball(radius * 0.14, (0, -radius * 0.34, -radius * 0.98), red, u=6, v=4))
    m = Matrix.Translation(Vector(at))
    for angle, axis in ((rot[2], "Z"), (rot[1], "Y"), (rot[0], "X")):
        if angle:
            m = m @ Matrix.Rotation(angle, 4, axis)
    for ob in parts:
        ob.data.transform(m)


def snow_cap(x0, x1, y0, y1, z, thick, material=None, wobble=0.05, n=28, seed=0.0):
    """A soft pillow of snow on a flat top."""
    material = material or mat("v_snow", "f2f6fc", rough=0.9)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    rx, ry = (x1 - x0) / 2, (y1 - y0) / 2
    bm = bmesh.new()
    rings = []
    for grow, height in ((1.0, 0.0), (1.0, thick * 0.55), (0.93, thick * 0.9), (0.72, thick)):
        ring = []
        for k in range(n):
            a = math.tau * k / n
            # A rounded rectangle, with a wobble so that it does not look machined.
            c, s = math.cos(a), math.sin(a)
            e = 6.0
            scale = (abs(c) ** e + abs(s) ** e) ** (-1 / e)
            wave = 1 + wobble * (math.sin(a * 5 + seed) * 0.6 + math.sin(a * 9 + seed * 2.3) * 0.4)
            ring.append(bm.verts.new((cx + rx * c * scale * grow * wave, cy + ry * s * scale * grow * wave, z + height)))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new((r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]))
    top = bm.verts.new((cx, cy, z + thick * 1.04))
    for k in range(n):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % n], top))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return make(bm, material, smooth=60.0)


def glow_disc(at, normal, radius, colour, strength=1.0, n=14):
    """A soft halo in front of a lamp. It faces along `normal`, so it shows from where the lamp shines."""
    into("glow")
    normal = Vector(normal).normalized()
    side = normal.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(normal)
    c = Vector(at) + normal * 0.03
    rgb = lin(colour)
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    rings = [[(bm.verts.new(c), strength)]]
    for part, alpha in ((0.3, 0.42), (0.62, 0.1), (1.0, 0.0)):
        rings.append([(bm.verts.new(c + (side * math.cos(math.tau * k / n) + up * math.sin(math.tau * k / n)) * radius * part),
                       strength * alpha) for k in range(n)])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(n):
            a, b = r1[k], r1[(k + 1) % n]
            corners = (r0[0], a, b) if len(r0) == 1 else (r0[k], a, b, r0[(k + 1) % n])
            f = bm.faces.new([v for v, _ in corners])
            for loop, (_, alpha) in zip(f.loops, corners):
                loop[layer] = rgb + [alpha]
    make(bm, shared("v_glow", 1.0, blend=True), smooth=0)
    into("body")


def merge(obs):
    """Joins objects into one, without baking colours. Used for cutters."""
    bm = bmesh.new()
    mats = []
    for ob in obs:
        start = len(bm.faces)
        bm.from_mesh(ob.data)
        bm.faces.ensure_lookup_table()
        remap = []
        for m in ob.data.materials:
            if m not in mats:
                mats.append(m)
            remap.append(mats.index(m))
        for f in bm.faces[start:]:
            f.material_index = remap[f.material_index]
        me = ob.data
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
    return make(bm, mats, smooth=0, name="merged")


def spans(y0, y1, count, gap=0.09):
    """Splits a stretch into `count` equal windows with a pillar between them."""
    width = (y1 - y0 - gap * (count - 1)) / count
    return [(y0 + k * (width + gap), y0 + k * (width + gap) + width) for k in range(count)]


# ---------------------------------------------------------------------------------------------
# Buses
# ---------------------------------------------------------------------------------------------

BLACK, GASKET, DARK = "0b0d11", "08090b", "15171b"
SEAT_COLOURS = ("27508f", "27508f", "2d5fa6")
COATS = ("b3122a", "1f7a55", "e0a030", "2d62a8", "6b3fa0", "d9d4c8", "c85a1e", "2f8f8f")
SKINS = ("eebb9c", "d9a07a", "f3cdb4", "b97f5a")
HAIR = ("3a2a1c", "1c1a18", "c9a55a", "7a4a2a")
WALL, FLOOR, RAIL = "d9d2c2", "3a4049", "f2c21a"
HEAD_GLOW, TAIL_GLOW, AMBER = "fff0c8", "ff2414", "ff9a14"


def person(x, y, z, k, hat=None):
    """A seated passenger: shoulders and a head, sometimes with a nisse hat. `z` is the seat height."""
    coat, skin = I(COATS[k % len(COATS)]), I(SKINS[k % len(SKINS)])
    box((0.4, 0.24, 0.52), (x, y, z + 0.27), coat, bevel=0.09, seg=1)
    ball(0.125, (x, y + 0.02, z + 0.66), skin, u=8, v=6)
    if (k % 3 == 0) if hat is None else hat:
        red, white = I("d3172e"), I("f4f1ea")
        cyl(0.135, 0.06, (x, y, z + 0.74), white, n=8)
        cyl(0.12, 0.26, (x, y - 0.03, z + 0.88), red, top=0.03, n=8, rot=(0.35, 0, 0))
        ball(0.045, (x, y - 0.12, z + 0.97), white, u=6, v=4)
    else:
        ball(0.13, (x, y - 0.015, z + 0.685), I(HAIR[k % 4]), scale=(1, 1, 0.8), u=8, v=4)


def seat(x, y, z, k=0, width=0.42):
    fabric = I(SEAT_COLOURS[k % len(SEAT_COLOURS)])
    box((width, 0.42, 0.11), (x, y, z - 0.05), fabric, bevel=0.035, seg=1)
    box((width, 0.1, 0.66), (x, y - 0.24, z + 0.3), fabric, bevel=0.04, seg=1, rot=(0.14, 0, 0))
    box((width * 0.5, 0.105, 0.14), (x, y - 0.275, z + 0.53), I("c8152a"), rot=(0.14, 0, 0))  # Headrest cover.


def sign(name, centre, right, up, width, height):
    """The lit face of a destination display. `game/vehicle_fx.gd` draws the dots on it."""
    c, r, u = Vector(centre), Vector(right).normalized() * width / 2, Vector(up).normalized() * height / 2
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    face = bm.faces.new([bm.verts.new(q) for q in (c - r - u, c + r - u, c + r + u, c - r + u)])
    for loop, st in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uv].uv = st
    return make(bm, mat(name, "ffb020", rough=0.4, emit=3.0), smooth=0)


def beam(at, to, r0, r1, alpha, colour=HEAD_GLOW, n=10):
    """A faint cone of light in the air in front of a lamp."""
    into("glow")
    a, b = Vector(at), Vector(to)
    d = (b - a).normalized()
    side = d.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(d)
    rgb = lin(colour)
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    rings = [[bm.verts.new(c + (side * math.cos(math.tau * k / n) + up * math.sin(math.tau * k / n)) * r) for k in range(n)]
             for c, r in ((a, r0), (a.lerp(b, 0.35), r0 + (r1 - r0) * 0.35), (b, r1))]
    for (r_a, r_b), (a0, a1) in zip(zip(rings, rings[1:]), ((alpha, alpha * 0.45), (alpha * 0.45, 0.0))):
        for k in range(n):
            f = bm.faces.new((r_a[k], r_a[(k + 1) % n], r_b[(k + 1) % n], r_b[k]))
            for loop in f.loops:
                loop[layer] = rgb + [a0 if loop.vert in r_a else a1]
    make(bm, shared("v_beam", 1.0, blend=True), smooth=80.0)
    into("body")


def bus_shell(s):
    """The painted body with its window openings, and the glass that fills them."""
    p, c = s["p"], s["colours"]
    L, H = p["levels"], p["H"]
    hw, yr, yf, zb = p["hw"], p["yr"], p["yf"], p["zb"]
    has_front, has_rear = s.get("front", True), s.get("rear", True)
    bows = (p["bowf"] if has_front else 0.0, p["bowr"] if has_rear else 0.0)
    names = bus_zone_names(H)
    wall, floor = s["wall"], s["floor"]
    paint = {k: P(v) for k, v in c.items()}
    black, under = P(BLACK), T("101215")

    def outer(part, i, j):
        z = names[j]
        if z == "under":
            return under
        if (part == "front" and not has_front) or (part == "rear" and not has_rear):
            return T(DARK)  # The end inside the bellows.
        if z == "skirt":
            return paint["skirt"]
        if z == "lower":
            return paint["main"]
        if z == "stripe":
            return paint["stripe"]
        if z == "band":
            return black
        if part == "front":
            return black if z == "cant" or j < len(names) - H - 2 else paint["roof"]
        if z == "cant":
            return paint["main"]
        return paint["roof"]

    wall_in, floor_in = I(WALL), I(FLOOR)
    into("body")
    bm, mats = loft(bus_halves(p), H, outer, *bows)
    shell = make(bm, mats, name="shell")
    bm, mats = loft(bus_halves(p, wall, floor), H, lambda part, i, j: floor_in if names[j] == "under" else wall_in, *bows)
    inner = make(bm, mats, name="inner")

    # Wheel boxes stay solid inside the cabin. The arches are cut into them from outside.
    radius, tyre = s["wheel"]
    arch = radius + 0.11
    top = radius + arch + 0.06
    boxes, arches = [], []
    for y in s["axles"]:
        for side in (-1, 1):
            boxes.append(box((0.54, arch * 2 + 0.2, top - floor + 0.2), (side * (hw - 0.25), y, (top + floor - 0.2) / 2), I("2b2f36")))
            outline = [(y - arch, zb - 0.2)] + [(y - arch * math.cos(math.radians(a)), radius + arch * math.sin(math.radians(a)))
                                                 for a in range(0, 181, 15)] + [(y + arch, zb - 0.2)]
            lo, hi = (hw - 0.44, hw + 0.2) if side > 0 else (-hw - 0.2, -hw + 0.44)
            arches.append(prism(outline, "x", lo, hi, T("0a0b0d")))
            trim = [(side * (hw + 0.004), y - (arch + 0.02) * math.cos(math.radians(a)), radius + (arch + 0.02) * math.sin(math.radians(a)))
                    for a in range(-20, 201, 20)]
            tube(trim, 0.028, T(GASKET), n=4)
    if boxes:
        boolean(inner, boxes)
    boolean(shell, inner)

    # Windows and doors. The same outlines cut the wall and keep the glass.
    wz0, wz1 = L["sill"] + 0.06, L["wtop"] - 0.05
    openings = []  # (axis, outline, lo, hi)
    for side, layout in ((1, s["right"]), (-1, s["left"])):
        lo, hi = (hw - 0.5, hw + 0.3) if side > 0 else (-hw - 0.3, -hw + 0.5)
        for kind, y0, y1 in layout:
            z0 = {"window": wz0, "door": zb + 0.16, "driver": wz0 - 0.16}[kind]
            openings.append(("x", rrect(y0, y1, z0, wz1, 0.07), lo, hi))
            if kind == "door":  # Two leaves with a rubber seal between them, and a kick plate.
                x = side * (hw - 0.012)
                box((0.03, 0.06, wz1 - z0), (x, (y0 + y1) / 2, (z0 + wz1) / 2), T(GASKET))
                box((0.03, y1 - y0, 0.3), (x, (y0 + y1) / 2, z0 + 0.15), P(BLACK))
                for y in (y0 + 0.12, y1 - 0.12):
                    box((0.03, 0.03, 0.5), (x - side * 0.04, (y + (y0 + y1) / 2) / 2 + (0.14 if y < (y0 + y1) / 2 else -0.14), 1.25), I(RAIL), node="interior")
    if has_front:
        w = s["windscreen"]
        openings.append(("y", rrect(-w[0], w[0], w[1], w[2], 0.13), yf - 1.0, yf + 0.5))
    if has_rear and "rear_window" in s:
        w = s["rear_window"]
        openings.append(("y", rrect(-w[0], w[0], w[1], w[2], 0.1), yr - 0.5, yr + 0.6))
    gasket = T(GASKET)
    boolean(shell, [prism(o[1], o[0], o[2], o[3], gasket) for o in openings] + arches)

    into("glass")
    glass = mat("v_glass", "0f1c26", rough=0.06, alpha=0.34)
    waste = mat("waste", "ff00ff")
    bm, mats = loft(bus_halves(p, 0.014), H, lambda part, i, j: glass, *bows)
    panes = make(bm, mats, name="panes")
    boolean(panes, merge([prism(o[1], o[0], o[2], o[3], waste) for o in openings]), "INTERSECT")
    drop_faces(panes, waste)
    into("body")


def bus_wheels(s):
    radius, tyre = s["wheel"]
    hw = s["p"]["hw"]
    for i, y in enumerate(s["axles"]):
        for side, tag in ((-1, "l"), (1, "r")):
            wheel("wheel_%s%d%s" % (s.get("tag", ""), i, tag), side * (hw - tyre / 2 - 0.035), y, radius, tyre)


def bus_front(s, h):
    p, L = s["p"], s["p"]["levels"]
    hw, yf, zb = p["hw"], p["yf"], p["zb"]
    black, chrome = P(BLACK), mat("v_chrome", RIM, rough=0.28, metal=0.9)
    head = lamp("v_head", HEAD_GLOW, 5.0)
    lz = s.get("lamp_z", 0.80)
    span = hw - p["Rf"]
    for side, tag in ((-1, "l"), (1, "r")):
        cx = side * span * 0.68
        y, yaw, _ = h.front(cx, lz)
        box((span * 0.56, 0.07, 0.25), (cx, y, lz), black, bevel=0.03, rot=(0, 0, yaw))
        for dx, r in ((-0.13, 0.085), (0.11, 0.095)):
            x = cx + side * dx
            y, yaw, _ = h.front(x, lz)
            cyl(r + 0.016, 0.03, (x, y + 0.03, lz), chrome, axis="y", n=14, rot=(0, 0, yaw))
            cyl(r, 0.03, (x, y + 0.042, lz), head, axis="y", n=14, rot=(0, 0, yaw))
            glow_disc((x, y + 0.06, lz), (math.sin(-yaw), math.cos(yaw), 0), 0.42, HEAD_GLOW, 0.85)
        # The headlamp beam starts between the two lamps of a side.
        y, yaw, _ = h.front(cx, lz)
        beam((cx, y + 0.08, lz), (cx * 1.25, y + 11.0, 0.35), 0.16, 1.5, 0.11)
        # Indicator on the rounded corner.
        a = math.radians(50)
        at = (side * (span + p["Rf"] * math.sin(a)), yf - p["Rf"] + p["Rf"] * math.cos(a), lz)
        box((0.16, 0.05, 0.2), at, lamp("v_ind_" + tag, AMBER, 0.6), bevel=0.015, seg=1, rot=(0, 0, -side * a))

    # Destination display behind the top of the windscreen.
    w = s["windscreen"]
    sw = min(w[0] * 2 - 0.3, 2.0)
    sz = w[2] - 0.06 - sw * 0.075
    y, _, tilt = h.front(sw / 2, sz)
    sh = sw * 18 / 120  # The display is 120 by 18 dots.
    box((sw + 0.12, 0.1, sh + 0.08), (0, y - 0.09, sz), I(BLACK), rot=(tilt, 0, 0), node="interior")
    sign("v_sign_front", (0, y - 0.03, sz), (-1, 0, 0), (0, -math.sin(tilt), math.cos(tilt)), sw, sh)

    # Wipers, parked low on the glass.
    for side in (-1, 1):
        pts = []
        for t in (0.0, 0.5, 1.0):
            x, z = side * (0.5 - 0.42 * t) - 0.12, w[1] + 0.06 + 0.2 * t
            y, _, _ = h.front(x, z)
            pts.append((x, y + 0.03, z))
        tube(pts, 0.012, T(DARK), n=3)
        x, z = pts[-1][0], pts[-1][2]
        blade = []
        for dx in (-0.34, 0.0, 0.34):
            y, _, _ = h.front(x + dx, z + abs(dx) * 0.1)
            blade.append((x + dx, y + 0.028, z - dx * side * 0.1))
        tube(blade, 0.016, T(GASKET), n=3)

    # Mirrors on arms from the top corners.
    mz = L["wtop"] - 0.05
    for side in (-1, 1):
        x0 = side * (h.side(mz) - 0.03)
        arm = [(x0, yf - 0.42, mz + 0.12), (side * (hw + 0.2), yf - 0.2, mz + 0.05), (side * (hw + 0.24), yf - 0.12, mz - 0.3)]
        tube(arm, 0.026, T(DARK), n=5)
        box((0.09, 0.17, 0.4), (side * (hw + 0.24), yf - 0.12, mz - 0.47), black, bevel=0.035)
        box((0.02, 0.12, 0.32), (side * (hw + 0.24) - side * 0.035, yf - 0.165, mz - 0.47), chrome, rot=(0, 0, side * 0.5))

    # Number plate and the wreath.
    pz = zb + 0.17
    y, _, _ = h.front(0, pz)
    box((0.54, 0.02, 0.13), (0, y + 0.012, pz), T("f1f1ec"), bevel=0.01, seg=1)
    text("HO HO HO", 0.085, (0, y + 0.026, pz - 0.005), (math.pi / 2, 0, math.pi), T("15171b"), bold=0.002)
    if s.get("wreath", True):
        wz = s.get("wreath_z", 0.86)
        y, _, _ = h.front(0, wz)
        wreath((0, y + 0.07, wz), (0, 0, math.pi), s.get("wreath_r", 0.25))


def bus_rear(s, h):
    p, L, c = s["p"], s["p"]["levels"], s["colours"]
    hw, yr, zb = p["hw"], p["yr"], p["zb"]
    black, chrome = P(BLACK), mat("v_chrome", RIM, rough=0.28, metal=0.9)
    span = hw - p["Rr"]
    lamps = (("v_reverse", "f4f6ff", 0.05), ("v_ind_%s", AMBER, 0.6), ("v_brake", TAIL_GLOW, 0.8), ("v_tail", TAIL_GLOW, 2.2))
    z0 = s.get("tail_z", 0.72)
    grille_z = s.get("grille_z", 0.8)
    for side, tag in ((-1, "l"), (1, "r")):
        x = side * (span - 0.12)
        y, yaw, _ = h.rear(x, 1.0)
        box((0.2, 0.06, 0.66), (x, y, z0 + 0.225), black, bevel=0.03, rot=(0, 0, yaw))
        for k, (name, colour, emit) in enumerate(lamps):
            name = name % tag if "%" in name else name
            cyl(0.066, 0.03, (x, y - 0.03, z0 + 0.15 * k), lamp(name, colour, emit), axis="y", n=12, rot=(0, 0, yaw))
        glow_disc((x, y - 0.06, z0 + 0.45), (0, -1, 0), 0.3, TAIL_GLOW, 0.6)
        # Marker lamps on the top corners.
        y, yaw, _ = h.rear(x, L["cant"])
        box((0.14, 0.04, 0.05), (x, y - 0.012, L["cant"] - 0.06), lamp("v_tail", TAIL_GLOW, 2.2), bevel=0.012, seg=1, rot=(0, 0, yaw))

    # A full-width brake strip under the rear window: the chase camera looks straight at it.
    bz = L["sill"] + 0.13
    y, _, _ = h.rear(span * 0.7, bz)
    box((span * 1.5, 0.03, 0.055), (0, y - 0.012, bz), lamp("v_brake", TAIL_GLOW, 0.8), bevel=0.012, seg=1)

    # Engine cover: two grilles with slats.
    for side in (-1, 1):
        gx = side * span * 0.5
        y, yaw, _ = h.rear(gx, grille_z)
        box((span * 0.42, 0.02, 0.3), (gx, y - 0.006, grille_z), T("0c0d10"), rot=(0, 0, yaw))
        for k in range(5):
            box((span * 0.4, 0.035, 0.022), (gx, y - 0.014, grille_z - 0.11 + 0.055 * k), T("23262b"), rot=(0.5, 0, yaw))
    pz = zb + 0.17
    y, _, _ = h.rear(0, pz)
    box((0.54, 0.02, 0.13), (0, y - 0.012, pz), T("f1f1ec"), bevel=0.01, seg=1)
    text("HO HO HO", 0.085, (0, y - 0.026, pz - 0.005), (math.pi / 2, 0, 0), T("15171b"), bold=0.002)
    cyl(0.05, 0.3, (-span * 0.72, y + 0.1, zb + 0.02), chrome, axis="y", n=8)
    # Fleet name on the stripe, and a wreath on the engine cover.
    nz = (L["stripe"] + L["sill"]) / 2
    y, _, _ = h.rear(0, nz)
    text(FLEET, 0.115, (0, y - 0.008, nz), (math.pi / 2, 0, 0), P(c["main"]), shear=0.2, bold=0.003)
    y, _, _ = h.rear(0, grille_z)
    wreath((0, y - 0.07, grille_z + 0.04), (0, 0, 0), 0.2)
    if "rear_window" in s:
        w = s["rear_window"]
        y, _, tilt = h.rear(0, w[2] - 0.17)
        sign("v_sign_rear", (-w[0] + 0.42, y + 0.07, w[2] - 0.17), (1, 0, 0), (0, math.sin(tilt), math.cos(tilt)), 0.62, 0.24)
        box((0.7, 0.06, 0.3), (-w[0] + 0.42, y + 0.11, w[2] - 0.17), I(BLACK), node="interior")


def bus_sides(s, h):
    p, L, c = s["p"], s["p"]["levels"], s["colours"]
    hw, zb = p["hw"], p["zb"]
    # The big fleet name on the side without doors, and a small one above the windows on both sides.
    if "name_y" in s:
        z = (L["skirt"] + L["stripe"]) / 2
        text(FLEET, s.get("name_size", 0.3), (-hw - 0.006, s["name_y"], z), (math.pi / 2, 0, -math.pi / 2), P(c["stripe"]), shear=0.2, bold=0.006)
    if "small_name_y" in s:
        z = (L["wtop"] + L["cant"]) / 2
        for side in (-1, 1):
            text(FLEET, 0.12, (side * (h.side(z) + 0.006), s["small_name_y"], z), (math.pi / 2, 0, side * math.pi / 2), P(c["stripe"]), shear=0.2, bold=0.003)
    # Amber marker lamps along the skirt.
    for y in s.get("markers", []):
        for side in (-1, 1):
            box((0.03, 0.12, 0.05), (side * (hw + 0.004), y, L["skirt"] - 0.07), X(AMBER, 0), bevel=0.01, seg=1)
    # Line number in the first window behind the front door, on both sides.
    if "side_sign_y" in s:
        z = L["wtop"] - 0.22
        for side in (-1, 1):
            x = side * (h.side(z) - 0.05)
            sign("v_sign_side", (x, s["side_sign_y"], z), (0, side, 0), (0, 0, 1), 0.8, 0.2)
            box((0.03, 0.86, 0.26), (x - side * 0.02, s["side_sign_y"], z), I(BLACK), node="interior")


def fairy_lights(s, h, y0, y1, across_rear=False, across_front=False):
    """Fairy lights in swags along the roof edge."""
    L = s["p"]["levels"]
    z = L["cant"] + 0.07
    count = 0
    for side in (-1, 1):
        x = side * (h.side(z) + 0.02)
        steps = max(int((y1 - y0) / 0.14), 2)
        path = [(x, y0 + (y1 - y0) * k / steps, z - 0.06 * abs(math.sin(math.pi * k / steps * (y1 - y0) / 1.12))) for k in range(steps + 1)]
        count = bulbs(path, 0.28, start=count)
    if across_rear:
        path = []
        for k in range(13):
            x = (h.side(z) - s["p"]["Rr"]) * (k / 6 - 1)
            y, _, _ = h.rear(x, z)
            path.append((x, y - 0.02, z - 0.06 * abs(math.sin(math.pi * k / 6))))
        bulbs(path, 0.26, start=count)


def bus_roof(s, h):
    p = s["p"]
    zr = p["zr"] + p["crown"] * 0.6
    grey = P("cfd4da")
    for kind, y0, y1 in s.get("roof", []):
        if kind == "snow":
            snow_cap(-p["hw"] + 0.2, p["hw"] - 0.2, y0, y1, zr - 0.03, 0.12, seed=y0)
        elif kind == "unit":
            wide = p["hw"] * 1.18
            box((wide, y1 - y0, 0.17), (0, (y0 + y1) / 2, zr + 0.09), grey, bevel=0.06)
            for k in range(4):
                box((wide * 0.73, 0.05, 0.02), (0, y0 + 0.3 + k * 0.16, zr + 0.18), T("23262b"))
            snow_cap(-wide * 0.44, wide * 0.44, y0 + 0.9, y1 - 0.08, zr + 0.165, 0.08, seed=y0 + 1)
        elif kind == "hatch":
            box((p["hw"] * 0.63, y1 - y0, 0.08), (0, (y0 + y1) / 2, zr + 0.03), grey, bevel=0.03)


def bus_interior(s, h):
    p, L = s["p"], s["p"]["levels"]
    hw, yr, yf, zr = p["hw"], p["yr"], p["yf"], p["zr"]
    wall, floor = s["wall"], s["floor"]
    into("interior")
    dark, rail = I("2b2f36"), I(RAIL)
    inner = hw - wall
    step = s.get("platform")  # Raised floor behind this y.
    if step is not None:
        box((inner * 2, step - (yr + 0.12), 0.3), (0, (step + yr + 0.12) / 2, floor + 0.15), I(FLOOR))
    doors = [(y0, y1) for kind, y0, y1 in s["right"] if kind == "door"]
    seats = s.get("seat_x", (0.5, 0.93))
    aisle = s.get("aisle", 0.42)
    driver = s.get("driver_x", -0.62)
    k = 0
    for y in s["rows"]:
        lift = 0.3 if step is not None and y < step else 0.0
        over = any(abs(y - a) < 0.85 for a in s["axles"])
        for side in (-1, 1):
            if side > 0 and any(y0 - 0.3 < y < y1 + 0.35 for y0, y1 in doors):
                continue
            z = floor + 0.46 + max(lift, 0.34 if over else 0.0)
            mid = (seats[0] + seats[-1]) / 2
            if over and not lift:
                box((seats[-1] - seats[0] + 0.52, 0.5, 0.34), (side * mid, y - 0.02, floor + 0.17), dark)
            else:
                box((seats[-1] - seats[0] + 0.27, 0.2, z - floor - 0.1), (side * mid, y - 0.05, (z + floor - 0.1) / 2), dark)
            for x in seats if side < 0 else seats[:s.get("right_seats", 2)]:
                seat(side * x, y, z, k)
                if (k * 5 + 2) % 7 < 3:
                    person(side * x, y - 0.04, z, k)
                k += 1
    if s.get("bench") is not None:  # Five seats across the back.
        y = s["bench"]
        for x in s.get("bench_x", (-0.93, -0.465, 0.0, 0.465, 0.93)):
            seat(x, y, floor + s.get("bench_lift", 0.3) + 0.46, k)
            if k % 2 == 0:
                person(x, y - 0.04, floor + s.get("bench_lift", 0.3) + 0.46, k + 1)
            k += 1
    # Handrails: two along the ceiling, and poles at the doors and along the aisle.
    y0, y1 = s["rails"]
    for side in (-1, 1):
        tube([(side * aisle, y0, zr - 0.62), (side * aisle, y1, zr - 0.62)], 0.018, rail, n=5)
        for y in s.get("poles", []):
            tube([(side * aisle, y, floor + (0.3 if step is not None and y < step else 0.0)), (side * aisle, y, zr - 0.62)], 0.018, rail, n=5)
    for y0, y1 in doors:
        for y in (y0 - 0.06, y1 + 0.06):
            tube([(inner - 0.42, y, floor), (inner - 0.42, y, zr - 0.2)], 0.02, rail, n=5)
    # Ceiling lights.
    y0, y1 = s["rails"]
    for side in (-1, 1):
        box((0.2, y1 - y0 + 0.6, 0.03), (side * inner * 0.5, (y0 + y1) / 2, zr - wall - 0.04), I("ffedc4", lamp=True))
    if s.get("front", True):  # The cab: dashboard, wheel, seat and a driver with a nisse hat.
        dy = yf - s.get("cab", 1.2)
        dz = L["sill"] - 0.12
        deep = s.get("dash", 0.5)
        box((inner * 2 - 0.1, deep, dz - floor), (0, yf - 0.25 - deep / 2, (dz + floor) / 2), dark, bevel=0.06, seg=1)
        seat(driver, dy, floor + 0.58, 1, width=0.46)
        box((0.3, 0.3, 0.5), (driver, dy, floor + 0.25), dark)
        person(driver, dy - 0.04, floor + 0.58, 3, hat=True)
        ring = [(driver + 0.21 * math.cos(math.tau * i / 12), dy + 0.45 + 0.21 * math.sin(math.tau * i / 12) * 0.5,
                 dz + 0.12 + 0.21 * math.sin(math.tau * i / 12) * 0.86) for i in range(12)]
        tube(ring, 0.02, I("15171b"), n=4, closed=True)
        tube([(driver, dy + 0.47, dz + 0.1), (driver, dy + 0.62, dz - 0.1)], 0.03, I("15171b"), n=4)
        if s.get("cab_walls", True):
            box((0.05, 0.9, 1.25), (driver + 0.46, dy - 0.2, floor + 0.62), dark)  # Cab door.
            box((inner + driver - 0.03 + 0.46, 0.05, 1.25), ((driver + 0.46 - inner) / 2, dy - 0.42, floor + 0.62), dark)  # Partition behind the driver.
    into("body")


BUS = {
    "p": dict(hw=1.275, yr=-4.41, yf=4.35, zb=0.30, zr=2.90, crown=0.05, rb=0.08, rr=0.26, tumble=0.05,
              levels=dict(skirt=0.60, stripe=1.02, sill=1.20, wtop=2.36, cant=2.56),
              Rf=0.34, Rr=0.22, rollf=0.10, rollr=0.06, rakef=0.20, raker=0.05, rake_z=1.15, fade=0.9, H=4, bowf=0.10, bowr=0.04),
    "colours": dict(main="b3122a", stripe="f2e8d5", roof="f2e8d5", skirt="7d0c1c"),
    "wall": 0.06, "floor": 0.42,
    "wheel": (0.5, 0.3),
    "axles": (2.3, -2.55),
    "right": [("door", 2.98, 3.98)] + [("window", a, b) for a, b in spans(0.9, 2.86, 2)] + [("door", -0.55, 0.75)]
             + [("window", a, b) for a, b in spans(-4.12, -0.7, 3)],
    "left": [("driver", 2.98, 3.98)] + [("window", a, b) for a, b in spans(-4.12, 2.86, 7)],
    "windscreen": (1.14, 1.2, 2.74),
    "rear_window": (0.95, 1.5, 2.3),
    "name_y": -0.12, "small_name_y": -1.9, "markers": (-3.6, -1.2, 1.2, 3.5), "side_sign_y": 2.4,
    "roof": [("snow", -4.15, 3.85), ("unit", -2.6, -0.4), ("hatch", 1.6, 2.4)],
    "rows": (-3.2, -2.4, -1.6, -0.8, 0.0, 0.8, 1.6, 2.35), "bench": -3.98, "platform": -1.95,
    "rails": (-3.6, 2.6), "poles": (-2.8, -1.2, 1.2),
}


def xmas_tree(x, y0, y1, z, radius=0.34):
    """A Christmas tree on its side, tied to the roof. The top points to the rear."""
    green, dark = T("1f6b33"), T("17522a")
    length = y1 - y0
    cyl(0.05, 0.3, (x, y1 - 0.05, z + radius * 0.75), T("5b3a1e"), axis="y", n=6)
    for k in range(5):
        t = k / 5
        r = radius * (1.0 - t * 0.72)
        cyl(r, length * 0.3, (x, y1 - 0.3 - length * 0.17 * k, z + radius * 0.75), dark if k % 2 else green, axis="y", top=r * 0.35, n=9,
            rot=(math.pi, 0, 0))
    for y in (y0 + length * 0.3, y1 - length * 0.3):  # Rope over the tree, down to the roof edge.
        tube([(x - radius * 1.15, y, z), (x - radius * 0.6, y, z + radius * 1.3), (x + radius * 0.6, y, z + radius * 1.3), (x + radius * 1.15, y, z)],
             0.012, T("c9a24a"), n=3)


def antlers(x, y, z):
    """Reindeer antlers, as on a car that is dressed up for Christmas."""
    brown = T("7a4a25")
    for side in (-1, 1):
        base = Vector((side * x, y, z))
        tube([base, base + Vector((side * 0.05, 0, 0.28)), base + Vector((side * 0.16, -0.03, 0.52))], 0.03, brown, n=5)
        tube([base + Vector((side * 0.05, 0, 0.26)), base + Vector((side * 0.24, 0.02, 0.36))], 0.024, brown, n=5)
        tube([base + Vector((side * 0.1, -0.015, 0.4)), base + Vector((-side * 0.04, 0.0, 0.56))], 0.022, brown, n=5)


def bellows(y, radius, z0, z1):
    """The joint of the articulated bus: a pleated drum around the pivot. It is round, so the rear half
    can swing to any angle without a gap."""
    n = 44
    outline = [((radius - (0.07 if k % 2 else 0.0)) * math.cos(math.tau * k / n), y + (radius - (0.07 if k % 2 else 0.0)) * math.sin(math.tau * k / n))
               for k in range(n)]
    prism(outline, "z", z0, z1, T("24272c"), smooth=0)
    cyl(radius - 0.1, 0.06, (0, y, z1 + 0.02), T("2e3238"), n=22)
    snow_cap(-radius * 0.74, radius * 0.74, y - radius * 0.74, y + radius * 0.74, z1 + 0.04, 0.09, wobble=0.04, n=20, seed=2.0)


def build_bus():
    s = BUS
    h = Hull(s["p"])
    bus_shell(s)
    bus_wheels(s)
    bus_front(s, h)
    bus_rear(s, h)
    bus_sides(s, h)
    bus_roof(s, h)
    fairy_lights(s, h, s["p"]["yr"] + 0.3, s["p"]["yf"] - 0.5, across_rear=True)
    bus_interior(s, h)
    export("bus")


MINIBUS = {
    "p": dict(hw=1.075, yr=-2.92, yf=2.87, zb=0.30, zr=2.50, crown=0.04, rb=0.08, rr=0.24, tumble=0.06,
              levels=dict(skirt=0.54, stripe=0.90, sill=1.06, wtop=2.02, cant=2.20),
              Rf=0.30, Rr=0.20, rollf=0.12, rollr=0.06, rakef=0.50, raker=0.06, rake_z=0.98, fade=0.9, H=4, bowf=0.08, bowr=0.03),
    "colours": dict(main="e8a917", stripe="f2e8d5", roof="e8a917", skirt="9a6a08"),
    "wall": 0.055, "floor": 0.40,
    "wheel": (0.38, 0.24),
    "axles": (1.72, -1.75),
    "right": [("driver", 0.98, 1.72)] + [("door", -0.25, 0.85)] + [("window", a, b) for a, b in spans(-2.66, -0.4, 2)],
    "left": [("driver", 0.98, 1.72)] + [("window", a, b) for a, b in spans(-2.66, 0.85, 3)],
    "windscreen": (0.93, 1.08, 2.12),
    "rear_window": (0.78, 1.3, 1.98),
    "name_y": -0.02, "name_size": 0.2, "markers": (-2.4, 0.55),
    "roof": [("snow", -2.7, 1.5)],
    "rows": (-1.9, -1.1, -0.3, 0.5), "bench": -2.55, "bench_x": (-0.72, -0.24, 0.24, 0.72), "bench_lift": 0.0,
    "seat_x": (0.32, 0.74), "right_seats": 1, "aisle": 0.0, "driver_x": -0.5, "cab": 1.55, "cab_walls": False, "dash": 0.75,
    "rails": (-2.3, 0.6), "poles": (),
    "lamp_z": 0.74, "tail_z": 0.62, "grille_z": 0.7, "wreath": False,
}


def build_minibus():
    s = MINIBUS
    p = s["p"]
    h = Hull(p)
    bus_shell(s)
    bus_wheels(s)
    bus_front(s, h)
    bus_rear(s, h)
    bus_sides(s, h)
    bus_roof(s, h)
    fairy_lights(s, h, p["yr"] + 0.25, p["yf"] - 0.95, across_rear=True)
    bus_interior(s, h)
    # Rudolf: a red nose that glows, and antlers.
    y, _, _ = h.front(0, 0.82)
    ball(0.15, (0, y + 0.09, 0.82), X("ff2a1a", 0), u=12, v=8)
    antlers(p["hw"] - 0.2, p["yf"] - 1.15, p["zr"] - 0.02)
    xmas_tree(0.0, -2.5, 0.9, p["zr"] + 0.1)
    export("minibus")


def long_spec(front):
    """One half of the articulated bus. The joint is at y = 0 in both halves."""
    p = dict(hw=1.275, zb=0.30, zr=2.90, crown=0.05, rb=0.08, rr=0.26, tumble=0.05,
             levels=dict(skirt=0.60, stripe=1.02, sill=1.20, wtop=2.36, cant=2.56),
             rake_z=1.15, fade=0.9, H=4)
    s = {"p": p, "colours": dict(main="1f7a55", stripe="f2e8d5", roof="f2e8d5", skirt="13533a"), "wall": 0.06, "floor": 0.42,
         "wheel": (0.5, 0.3), "windscreen": (1.14, 1.2, 2.74), "rear_window": (0.95, 1.5, 2.3)}
    if front:
        p.update(yr=-0.1, yf=7.40, Rf=0.34, Rr=0.45, rollf=0.10, rollr=0.0, rakef=0.20, raker=0.0, bowf=0.10, bowr=0.0)
        s.update(front=True, rear=False, axles=(5.3, 1.75),
                 right=[("door", 6.0, 7.0)] + [("window", a, b) for a, b in spans(4.15, 5.86, 2)] + [("door", 2.7, 4.0)]
                 + [("window", a, b) for a, b in spans(1.0, 2.55, 2)],
                 left=[("driver", 6.0, 7.0)] + [("window", a, b) for a, b in spans(1.0, 5.86, 5)],
                 name_y=3.5, small_name_y=3.4, markers=(0.6, 3.4, 6.4), side_sign_y=5.4,
                 roof=[("snow", 0.75, 6.9), ("unit", 2.2, 4.4)],
                 rows=(1.5, 2.3, 3.1, 3.9, 4.7), rails=(1.2, 5.6), poles=(1.9, 3.5))
    else:
        p.update(yr=-6.96, yf=-0.4, Rf=0.45, Rr=0.22, rollf=0.0, rollr=0.06, rakef=0.0, raker=0.05, bowf=0.0, bowr=0.04)
        s.update(front=False, rear=True, tag="r", axles=(-4.9,),
                 right=[("window", a, b) for a, b in spans(-2.2, -1.42, 1)] + [("door", -3.65, -2.35)]
                 + [("window", a, b) for a, b in spans(-6.66, -3.8, 3)],
                 left=[("window", a, b) for a, b in spans(-6.66, -1.42, 5)],
                 small_name_y=-4.0, markers=(-6.2, -3.2, -1.2),
                 roof=[("snow", -6.7, -1.1), ("hatch", -3.3, -2.5)],
                 rows=(-5.7, -4.9, -4.1, -3.3, -2.5, -1.7), bench=-6.5, platform=-4.0, rails=(-6.0, -1.5), poles=(-4.5, -2.0))
    return s


def build_longbus_front():
    s = long_spec(True)
    p = s["p"]
    h = Hull(p)
    bus_shell(s)
    bus_wheels(s)
    bus_front(s, h)
    bus_sides(s, h)
    bus_roof(s, h)
    fairy_lights(s, h, 0.95, p["yf"] - 0.5)
    bus_interior(s, h)
    bellows(-0.4, 1.24, 0.36, 2.84)
    export("longbus_front")


def build_longbus_rear():
    s = long_spec(False)
    p = s["p"]
    h = Hull(p)
    bus_shell(s)
    bus_wheels(s)
    bus_rear(s, h)
    bus_sides(s, h)
    bus_roof(s, h)
    fairy_lights(s, h, p["yr"] + 0.3, -1.35, across_rear=True)
    bus_interior(s, h)
    export("longbus_rear")


# ---------------------------------------------------------------------------------------------
# Cars
# ---------------------------------------------------------------------------------------------

CAR_H = 3
CAR_ZONES = ["under"] * CAR_H + ["sill", "sill", "body", "body", "shoulder", "shoulder", "side_glass", "pillar", "pillar"] + ["top"] * CAR_H
CAR_GLASS = "0a1118"

# Side view of each body style, tail to nose: (y, shoulder height, top height).
CAR_STYLES = {
    "hatch": dict(
        line=[(-2.15, 0.78, 0.785), (-2.02, 0.90, 0.95), (-1.38, 0.90, 1.40), (-0.30, 0.88, 1.44), (0.28, 0.87, 1.36),
              (0.92, 0.84, 0.86), (1.85, 0.72, 0.725), (2.15, 0.60, 0.605)],
        windscreen=(0.28, 0.92), rear_window=(-2.02, -1.38), side_glass=[(-1.30, -0.36), (-0.28, 0.72)],
        zb=0.24, roof=0.64, wheel=(0.33, 0.21), axles=(1.33, -1.33)),
    "sedan": dict(
        line=[(-2.15, 0.80, 0.805), (-2.00, 0.92, 0.925), (-1.45, 0.93, 0.94), (-0.95, 0.90, 1.40), (-0.20, 0.88, 1.43),
              (0.35, 0.87, 1.36), (0.98, 0.84, 0.86), (1.88, 0.72, 0.725), (2.15, 0.60, 0.605)],
        windscreen=(0.35, 0.98), rear_window=(-1.45, -0.95), side_glass=[(-0.93, -0.30), (-0.22, 0.78)],
        zb=0.24, roof=0.63, wheel=(0.33, 0.21), axles=(1.35, -1.30)),
    "wagon": dict(
        line=[(-2.15, 0.80, 0.82), (-2.05, 0.92, 1.00), (-1.82, 0.92, 1.42), (-0.30, 0.89, 1.46), (0.30, 0.87, 1.38),
              (0.95, 0.84, 0.86), (1.87, 0.72, 0.725), (2.15, 0.60, 0.605)],
        windscreen=(0.30, 0.95), rear_window=(-2.05, -1.82), side_glass=[(-1.76, -1.02), (-0.94, -0.34), (-0.26, 0.74)],
        zb=0.24, roof=0.65, wheel=(0.33, 0.21), axles=(1.35, -1.32)),
    "suv": dict(
        line=[(-2.15, 0.90, 0.92), (-2.06, 1.02, 1.10), (-1.80, 1.02, 1.63), (-0.30, 1.00, 1.67), (0.35, 0.98, 1.59),
              (0.98, 0.95, 0.97), (1.90, 0.86, 0.865), (2.15, 0.72, 0.725)],
        windscreen=(0.35, 0.98), rear_window=(-2.06, -1.80), side_glass=[(-1.74, -1.02), (-0.94, -0.34), (-0.26, 0.78)],
        zb=0.30, roof=0.68, wheel=(0.37, 0.24), axles=(1.35, -1.32), cladding=True),
    "van": dict(
        line=[(-2.15, 0.96, 1.86), (-2.04, 1.00, 1.92), (0.55, 1.00, 1.94), (1.02, 0.98, 1.80), (1.60, 0.95, 0.99),
              (2.00, 0.88, 0.885), (2.15, 0.74, 0.745)],
        windscreen=(1.02, 1.60), rear_window=None, side_glass=[(0.50, 1.34)],
        zb=0.28, roof=0.80, wheel=(0.35, 0.22), axles=(1.38, -1.30)),
}


def car_halves(c, hw=0.94, nose=0.42, tail=0.3):
    """Cross-sections of a car body, with the y of every section."""
    H = CAR_H
    line = c["line"]
    yr, yf = line[0][0], line[-1][0]
    ys = [q[0] for q in line] + [yf - nose, yr + tail]
    for rng in [c["windscreen"], c["rear_window"]] + c["side_glass"]:
        if rng:
            ys += list(rng)
    for a in (30, 55, 75):
        s = math.sin(math.radians(a))
        ys += [yf - nose * (1 - s), yr + tail * (1 - s)]
    ys = sorted(set(round(y, 4) for y in ys))

    def at(y):
        for (y0, s0, t0), (y1, s1, t1) in zip(line, line[1:]):
            if y0 <= y <= y1:
                f = (y - y0) / (y1 - y0)
                return s0 + (s1 - s0) * f, t0 + (t1 - t0) * f
        return line[-1][1], line[-1][2]

    halves = []
    for y in ys:
        sh, top = at(y)
        w = hw
        if yf - y < nose:
            w = hw - nose + math.sqrt(max(nose ** 2 - (nose - (yf - y)) ** 2, 0.0))
        if y - yr < tail:
            w = hw - tail + math.sqrt(max(tail ** 2 - (tail - (y - yr)) ** 2, 0.0))
        w *= 1.0 - 0.05 * max(0.0, (y - 0.6) / (yf - 0.6)) ** 2  # The nose is a little narrower.
        zb = c["zb"] + 0.07 * max(0.0, 1 - min(yf - y, y - yr) / 0.3) ** 2  # The bumpers tuck up.
        g = max(top - sh, 0.004)
        rb, rs = 0.07, 0.05
        rr = min(0.1, g * 0.45)
        hr = c["roof"] * w / hw
        half = [((w - rb) * q / H, zb) for q in range(H + 1)]
        half += [(w - rb + rb * 0.707, zb + rb - rb * 0.707), (w, zb + rb)]
        half += [(w + 0.015, zb + (sh - zb) * 0.5), (w, sh - rs)]
        half += [(w - rs + rs * 0.707, sh - rs + rs * 0.707), (w - rs, sh)]
        half += [(hr + rr, top - rr), (hr + rr * 0.707, top - rr + rr * 0.707), (hr, top)]
        crown = 0.035 * min(g / 0.4, 1.0) + 0.012
        half += [(hr * (1 - q / H), top + crown * math.sin(math.pi / 2 * q / H)) for q in range(1, H + 1)]
        halves.append([Vector((x, y, z)) for x, z in half])
    return halves, ys


def within(y, ranges):
    return any(r and r[0] < y < r[1] for r in ranges)


def car(name, style, colour, lit=True, parked=False, extras=()):
    """A car. `lit` cars have lamps that glow and beams. Parked cars are dark, with snow on them and
    with the wheels in the body mesh."""
    c = CAR_STYLES[style]
    hw = 0.94
    halves, ys = car_halves(c, hw)
    paint, glass, dark = P(colour), P(CAR_GLASS), T("131519")
    clad = T("1d2025") if c.get("cladding") else paint
    head = lamp("v_head", HEAD_GLOW, 5.0) if lit else T("c4cad2")
    tail = lamp("v_tail", TAIL_GLOW, 2.5) if lit else T("5a1212")
    last = len(ys) - 2

    def zone(part, i, j):
        z = CAR_ZONES[j]
        if z == "under":
            return dark
        if part == "side":
            y = (ys[i] + ys[i + 1]) / 2
            if z == "sill":
                return clad
            if j == CAR_H + 3 or z == "shoulder":  # Lamps wrap round the corners, in the upper body strip.
                if i >= last - 2 and ys[-1] - y < 0.34:
                    return head
                if i <= 2 and y - ys[0] < 0.26:
                    return tail
            if z == "side_glass":
                return glass if within(y, c["side_glass"]) else paint
            if z == "top":
                return glass if within(y, [c["windscreen"], c["rear_window"]]) else paint
            return paint
        outer = i == 0 or i == 2 * CAR_H - 1
        if z == "sill":
            return dark
        if j == CAR_H + 3:
            return (head if part == "front" else tail) if outer else (dark if part == "front" else paint)
        if z == "side_glass" and part == "rear" and style == "van":
            return paint
        return paint

    into("body")
    bm, mats = loft(halves, CAR_H, zone, 0.09, 0.05)
    body = make(bm, mats, name="car")
    radius, tyre = c["wheel"]
    arch = radius + 0.06
    cuts = []
    for y in c["axles"]:
        for side in (-1, 1):
            outline = [(y - arch, -0.1)] + [(y - arch * math.cos(math.radians(a)), radius + arch * math.sin(math.radians(a)))
                                             for a in range(0, 181, 20)] + [(y + arch, -0.1)]
            lo, hi = (hw - 0.3, hw + 0.2) if side > 0 else (-hw - 0.2, -hw + 0.3)
            cuts.append(prism(outline, "x", lo, hi, T("0a0b0d")))
    boolean(body, cuts)
    for i, y in enumerate(c["axles"]):
        for side, tag in ((-1, "l"), (1, "r")):
            wheel(None if parked else "wheel_%d%s" % (i, tag), side * (hw - tyre / 2 - 0.03), y, radius, tyre, style="car")

    line = c["line"]
    nose_z, tail_z = line[-1][1], line[0][1]
    yf, yr = line[-1][0], line[0][0]
    cowl = c["windscreen"][1]
    sh = next(s for y, s, t in line if y >= cowl - 0.01)
    for side in (-1, 1):  # Door mirrors.
        box((0.16, 0.09, 0.1), (side * (hw + 0.05), cowl - 0.22, sh + 0.07), paint, bevel=0.03, seg=1)
    box((0.5, 0.02, 0.11), (0, yf + 0.085, c["zb"] + 0.2), T("f1f1ec"))
    box((0.5, 0.02, 0.11), (0, yr - 0.045, c["zb"] + 0.26), T("f1f1ec"))
    roof = [(y, t) for y, s, t in line if t - s > 0.4]
    ry0, ry1, rz = roof[0][0], roof[-1][0], max(t for y, t in roof)
    hr = c["roof"]
    if lit:
        lz = c["zb"] + (nose_z - c["zb"]) * 0.62
        for side in (-1, 1):
            x = side * (hw - 0.3)
            glow_disc((x, yf + 0.05, lz), (side * 0.15, 1, 0), 0.55, HEAD_GLOW, 0.8)
            beam((x, yf + 0.06, lz), (x * 1.3, yf + 9.0, 0.3), 0.12, 1.3, 0.1)
            glow_disc((x, yr - 0.03, c["zb"] + (tail_z - c["zb"]) * 0.7), (side * 0.1, -1, 0), 0.26, TAIL_GLOW, 0.55)
        # A pool of light on the road in front of the car.
        into("glow")
        bm = bmesh.new()
        layer = bm.loops.layers.float_color.new("Col")
        rgb = lin(HEAD_GLOW)
        rows = []
        for y, half, alpha in ((yf + 0.4, 0.75, 0.0), (yf + 2.2, 1.5, 0.5), (yf + 5.5, 2.1, 0.3), (yf + 11.0, 2.7, 0.0)):
            rows.append([(bm.verts.new((half * u, y, 0.06)), alpha * (1 - abs(u) ** 2)) for u in (-1, -0.55, 0, 0.55, 1)])
        for r0, r1 in zip(rows, rows[1:]):
            for k in range(4):
                corners = (r0[k], r0[k + 1], r1[k + 1], r1[k])
                f = bm.faces.new([v for v, _ in corners])
                for loop, (_, alpha) in zip(f.loops, corners):
                    loop[layer] = rgb + [alpha]
        make(bm, shared("v_glow", 1.0, blend=True), smooth=0)
        into("body")
    if parked:  # Snow on the roof, the bonnet and the boot.
        snow_cap(-hr * 0.92, hr * 0.92, ry0 + 0.02, ry1 - 0.02, rz - 0.015, 0.11, wobble=0.04, n=20, seed=len(name))
        if style != "van":
            bz = next(s for y, s, t in line if y >= cowl + 0.3)
            snow_cap(-hw * 0.72, hw * 0.7, cowl + 0.12, yf - 0.42, bz - 0.04, 0.09, wobble=0.05, n=16, seed=len(name) + 2)
        if style == "sedan":
            snow_cap(-hw * 0.7, hw * 0.7, yr + 0.2, c["rear_window"][0] - 0.02, 0.9, 0.07, wobble=0.05, n=16, seed=5)
    if "box" in extras:  # A roof box on bars.
        for y in (ry0 + 0.35, ry1 - 0.3):
            box((hr * 2 + 0.1, 0.05, 0.04), (0, y, rz + 0.05), T("23262b"))
        box((0.78, 1.7, 0.3), (0.12, (ry0 + ry1) / 2 - 0.05, rz + 0.22), T("1a1c20"), bevel=0.11)
    if "tree" in extras:
        xmas_tree(0.0, ry0 - 0.5, ry1 + 0.2, rz + 0.02, radius=0.3)
    if "taxi" in extras:
        box((0.5, 0.16, 0.15), (0, (ry0 + ry1) / 2 + 0.2, rz + 0.1), lamp("v_taxi", "ffd23f", 3.0) if lit else T("e8c84a"), bevel=0.04)
        for side in (-1, 1):
            text("TAXI", 0.09, (0, (ry0 + ry1) / 2 + 0.2 + side * 0.083, rz + 0.1), (math.pi / 2, 0, 0 if side < 0 else math.pi), T("15171b"), bold=0.004)
    if "ladder" in extras:  # A van with a ladder on the roof.
        for side in (-1, 1):
            tube([(0.3 + side * 0.17, ry0 + 0.2, rz + 0.1), (0.3 + side * 0.17, ry1 - 0.1, rz + 0.1)], 0.02, T("aeb4bb"), n=4)
        for k in range(8):
            y = ry0 + 0.35 + k * (ry1 - ry0 - 0.6) / 7
            tube([(0.13, y, rz + 0.1), (0.47, y, rz + 0.1)], 0.015, T("aeb4bb"), n=4)
        for y in (ry0 + 0.5, ry1 - 0.5):
            box((hr * 2 + 0.1, 0.05, 0.05), (0, y, rz + 0.05), T("23262b"))
    export(name)


CARS = {
    # Moving traffic: lamps on, wheels as nodes.
    "car_blue": ("hatch", "2d62a8", True, False, ()),
    "car_grey": ("sedan", "7d8792", True, False, ()),
    "car_red": ("wagon", "a81c22", True, False, ("box",)),
    "car_white": ("van", "e9ebee", True, False, ("ladder",)),
    "car_green": ("suv", "1e5a3c", True, False, ("tree",)),
    "car_taxi": ("sedan", "f2f2ee", True, False, ("taxi",)),
    "car_black": ("suv", "16181d", True, False, ()),
    "car_orange": ("hatch", "d9651c", True, False, ()),
    # Parked: dark lamps, snow, one mesh.
    "car_parked_a": ("sedan", "66727f", False, True, ()),
    "car_parked_b": ("hatch", "8a1f24", False, True, ()),
    "car_parked_c": ("wagon", "23405f", False, True, ()),
    "car_parked_d": ("suv", "c9ccd1", False, True, ()),
    "car_parked_e": ("van", "d8dbe0", False, True, ()),
}

BUILDS = {"bus": build_bus, "minibus": build_minibus, "longbus_front": build_longbus_front, "longbus_rear": build_longbus_rear}
for car_name, car_args in CARS.items():
    BUILDS[car_name] = lambda n=car_name, a=car_args: car(n, *a)

os.makedirs(OUT, exist_ok=True)
for name, build in BUILDS.items():
    if ONLY and name not in ONLY:
        continue
    clear()
    build()
print("VEHICLES OK")
