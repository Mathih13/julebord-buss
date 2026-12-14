extends Control
## HUD module: a dot matrix display. The text is drawn small in a viewport of its own, and
## hud_led.gdshader turns every block of that picture into one LED.

const Style := preload("res://hud/hud_style.gd")
const SOURCE := 4  # Viewport pixels per LED.
const CAP_SHARE := 0.7  # Cap height of the face as a share of the font size.
const WIPE_SECONDS := 0.35

var cells := Vector2i(96, 20)
var view: SubViewport
var words: Label
var shown := ""
var wipe: Tween


## `led_pitch` is the size of one LED on the 1920x1080 canvas.
func setup(cell_count: Vector2i, led_pitch: float, colour := Style.AMBER) -> void:
	cells = cell_count
	size = Vector2(cells) * led_pitch
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view = SubViewport.new()
	view.size = cells * SOURCE
	view.disable_3d = true
	view.transparent_bg = false
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var night := ColorRect.new()
	night.color = Color.BLACK
	night.size = Vector2(view.size)
	view.add_child(night)
	words = Style.label("", Style.narrow(), 40, colour)
	words.size = Vector2(view.size)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view.add_child(words)
	var matrix := ShaderMaterial.new()
	matrix.shader = load("res://hud/hud_led.gdshader")
	matrix.set_shader_parameter("cells", Vector2(cells))
	material = matrix


## Shows a text at the first cap height (in LED rows) that fits on one line. The last one may wrap.
func show_text(text: String, cap_rows: Array = [11, 9, 7], animate := true) -> void:
	if text == shown:
		return
	shown = text
	var room := float((cells.x - 3) * SOURCE)
	var font: Font = Style.narrow()
	for i in cap_rows.size():
		var font_size := int(round(cap_rows[i] * SOURCE / CAP_SHARE))
		var fits := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= room
		if fits or i == cap_rows.size() - 1:
			words.add_theme_font_size_override("font_size", font_size)
			words.add_theme_constant_override("line_spacing", -int(font_size * 0.16))
			words.autowrap_mode = TextServer.AUTOWRAP_OFF if fits else TextServer.AUTOWRAP_WORD_SMART
			break
	words.text = text
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if wipe:
		wipe.kill()
	if animate and is_inside_tree():
		material.set_shader_parameter("reveal", 0.0)
		wipe = create_tween()
		wipe.tween_property(material, "shader_parameter/reveal", 1.0, WIPE_SECONDS)
	else:
		material.set_shader_parameter("reveal", 1.0)


func _draw() -> void:
	draw_texture_rect(view.get_texture(), Rect2(Vector2.ZERO, size), false)
