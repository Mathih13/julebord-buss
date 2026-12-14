extends RefCounted
## HUD module: colours, fonts and shared shapes for everything drawn in 2D. Tune the look here.

const GOLD := Color("ffd23f")  # Brand colour, the same as the route line.
const AMBER := Color("ffb326")  # A lit LED.
const SNOW := Color("f4f7ff")
const MUTED := Color("a8b7dd")
const INK := Color("0a1022")  # Outlines, and text on light shapes.
const PANEL := Color(0.031, 0.051, 0.118, 0.86)  # The dark glass behind every display.
const PANEL_SOLID := Color("0b1228")
const EDGE := Color(0.45, 0.56, 0.88, 0.45)
const TRACK := Color(1.0, 1.0, 1.0, 0.13)  # Empty part of a bar.
const RED := Color("ff5a5a")
const GREEN := Color("6fe39b")
const BLUE := Color("4fb7ff")
const ORANGE := Color("ff9a3d")
const PINK := Color("ff4fd8")
const SILVER := Color("d4dcec")
const BRONZE := Color("e39a63")
const RADIUS := 20
const SHADOW := Color(0.0, 0.0, 0.0, 0.38)
const LINE := "M1"  # The line number on the badges.
const FONTS := "res://assets/third_party/google-fonts/"
const DOT_PIXELS := 64

static var _cache := {}


## Display face: titles and numbers.
static func display() -> Font:
	return _font("lilita-one/LilitaOne-Regular.ttf")


## Text face.
static func text() -> Font:
	return _font("barlow/Barlow-SemiBold.ttf")


static func bold() -> Font:
	return _font("barlow/Barlow-Bold.ttf")


## Narrow face for small labels and for the LED displays.
static func narrow() -> Font:
	return _font("barlow-condensed/BarlowCondensed-Bold.ttf")


## The same face with figures of one width, so a number that changes does not move its neighbours.
static func figures(base: Font) -> Font:
	var key := "figures:%d" % base.get_instance_id()
	if not _cache.has(key):
		var variation := FontVariation.new()
		variation.base_font = base
		variation.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		_cache[key] = variation
	return _cache[key]


## The same face with wider letter spacing, for small caps labels.
static func spaced(base: Font, extra: int) -> Font:
	var key := "spaced:%d:%d" % [base.get_instance_id(), extra]
	if not _cache.has(key):
		var variation := FontVariation.new()
		variation.base_font = base
		variation.spacing_glyph = extra
		_cache[key] = variation
	return _cache[key]


static func _font(file: String) -> Font:
	if not _cache.has(file):
		var font: Font = load(FONTS + file) if ResourceLoader.exists(FONTS + file) else null
		_cache[file] = font if font != null else ThemeDB.fallback_font
	return _cache[file]


static func label(words: String, font: Font, font_size: int, colour := SNOW, outline := 0) -> Label:
	var node := Label.new()
	node.text = words
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", colour)
	if outline > 0:
		node.add_theme_color_override("font_outline_color", INK)
		node.add_theme_constant_override("outline_size", outline)
	return node


## Soft dark copy under a label, for text that stands on the 3D picture without a panel.
static func drop_shadow(node: Label, offset := 4, alpha := 0.55) -> void:
	node.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, alpha))
	node.add_theme_constant_override("shadow_offset_x", 0)
	node.add_theme_constant_override("shadow_offset_y", offset)
	node.add_theme_constant_override("shadow_outline_size", int(node.get_theme_constant("outline_size")))


static func flat(colour: Color, radius := RADIUS, edge := Color.TRANSPARENT, edge_width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	box.corner_detail = 10
	if edge_width > 0:
		box.border_color = edge
		box.set_border_width_all(edge_width)
	return box


## The shared panel: dark glass, a thin cool edge and a soft shadow.
static func panel(radius := RADIUS, colour := PANEL, edge := EDGE) -> StyleBoxFlat:
	var box := flat(colour, radius, edge, 2)
	box.shadow_color = SHADOW
	box.shadow_size = 16
	box.shadow_offset = Vector2(0, 6)
	return box


static func box(at: Vector2, extent: Vector2, style: StyleBox) -> Panel:
	var node := Panel.new()
	node.position = at
	node.size = extent
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", style)
	return node


## Empty room between two things in a row.
static func spacer(width: float) -> Control:
	var node := Control.new()
	node.custom_minimum_size.x = width
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## A row that lays its children out from left to right.
static func row(gap: int) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_constant_override("separation", gap)
	return node


## A plain container that lets the mouse through.
static func group(at := Vector2.ZERO, extent := Vector2.ZERO) -> Control:
	var node := Control.new()
	node.position = at
	node.size = extent
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## The gold line number badge of the bus.
static func line_badge(height: float) -> Panel:
	var badge := box(Vector2.ZERO, Vector2(height * 1.55, height), flat(GOLD, int(height * 0.24)))
	var number := label(LINE, display(), int(height * 0.74), INK)
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(number)
	return badge


## A keyboard key with its name on it, or with an icon of hud_icon.gd instead.
static func keycap(words: String, height := 50.0, icon := "") -> PanelContainer:
	var key := PanelContainer.new()
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap := flat(Color("eef2ff"), int(height * 0.2), Color("7f8db5"), 0)
	cap.border_width_bottom = int(height * 0.14)
	cap.border_color = Color("8795bd")
	cap.content_margin_left = height * 0.3
	cap.content_margin_right = height * 0.3
	cap.content_margin_top = height * 0.02
	cap.content_margin_bottom = height * 0.16
	key.add_theme_stylebox_override("panel", cap)
	key.custom_minimum_size = Vector2(height, height)
	if icon != "":
		var middle := CenterContainer.new()
		middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		middle.add_child(load("res://hud/hud_icon.gd").make(icon, height * 0.42, INK))
		key.add_child(middle)
		return key
	var name_of_key := label(words, bold(), int(height * 0.5), INK)
	name_of_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_of_key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key.add_child(name_of_key)
	return key


## Smooth filled shape. A plain polygon has hard edges, so a thin antialiased line goes round it.
static func fill(item: CanvasItem, points: PackedVector2Array, colour: Color) -> void:
	item.draw_colored_polygon(points, colour)
	var closed := points.duplicate()
	closed.append(points[0])
	item.draw_polyline(closed, colour, 1.2, true)


## Round dot from one shared picture. Many dots in a row are one draw call, and a circle from
## `draw_circle` is one draw call each. The item needs TEXTURE_FILTER_LINEAR_WITH_MIPMAPS.
static func dot(item: CanvasItem, at: Vector2, radius: float, colour: Color) -> void:
	if not _cache.has("dot"):
		var picture := Image.create(DOT_PIXELS, DOT_PIXELS, true, Image.FORMAT_RGBA8)
		var middle := Vector2(DOT_PIXELS, DOT_PIXELS) * 0.5
		for y in DOT_PIXELS:
			for x in DOT_PIXELS:
				var away := (Vector2(x + 0.5, y + 0.5) - middle).length()
				picture.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(DOT_PIXELS * 0.5 - 2.0 - away + 0.5, 0.0, 1.0)))
		picture.generate_mipmaps()
		_cache["dot"] = ImageTexture.create_from_image(picture)
	var half := radius * DOT_PIXELS / (DOT_PIXELS - 4.0)
	item.draw_texture_rect(_cache["dot"], Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), false, colour)


## Outline of a closed shape.
static func stroke(item: CanvasItem, points: PackedVector2Array, colour: Color, width: float) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	closed.append(points[1])
	item.draw_polyline(closed, colour, width, true)
