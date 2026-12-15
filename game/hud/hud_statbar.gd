extends ProgressBar
## HUD module: a stat of a vehicle as a row of blocks. It is still a range: the game sets `value`,
## and the blocks fill up to it with a short slide.

const Style := preload("res://hud/hud_style.gd")
const GAP := 8.0
const SPEED := 16.0  # Blocks per second.

var shown := 0.0
var empty := Style.flat(Style.TRACK, 8)
var full := Style.flat(Style.GOLD, 8)


func _init() -> void:
	show_percentage = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("background", StyleBoxEmpty.new())
	add_theme_stylebox_override("fill", StyleBoxEmpty.new())


func _process(dt: float) -> void:
	if shown != value and is_visible_in_tree():
		shown = move_toward(shown, value, dt * SPEED)
		queue_redraw()


func _draw() -> void:
	var count := maxi(int(max_value), 1)
	var width := (size.x - GAP * (count - 1)) / count
	for i in count:
		var block := Rect2(i * (width + GAP), 0, width, size.y)
		draw_style_box(empty, block)
		var part := clampf(shown - i, 0.0, 1.0)
		if part > 0.05:
			draw_style_box(full, Rect2(block.position, Vector2(width * part, size.y)))
