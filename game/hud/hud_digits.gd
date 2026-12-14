extends Control
## HUD module: a number in the display face. Every figure gets a box of the same width, so a number
## that changes every frame (clock, score, speed) does not make its neighbours jump.

const Style := preload("res://hud/hud_style.gd")

var text := "":
	set(value):
		if value != text:
			text = value
			queue_redraw()
var font: Font = Style.display()
var font_size := 64
var colour := Style.SNOW:
	set(value):
		if value != colour:
			colour = value
			queue_redraw()
var outline := 0
var outline_colour := Style.INK
var drop := 0.0  # Height of the dark copy under the figures. 0 for none.
var align := HORIZONTAL_ALIGNMENT_LEFT
var tight := 0.94  # Share of the widest figure that one box takes.

var _cell := 0.0
var _measured := 0


static func make(font_size_px: int, tint := Style.SNOW, outline_px := 0, align_to := HORIZONTAL_ALIGNMENT_LEFT) -> Control:
	var node: Control = load("res://hud/hud_digits.gd").new()
	node.font_size = font_size_px
	node.colour = tint
	node.outline = outline_px
	node.align = align_to
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Width of one figure box.
func cell() -> float:
	if _measured != font_size:
		_measured = font_size
		_cell = 0.0
		for figure in "0123456789":
			_cell = maxf(_cell, font.get_string_size(figure, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		_cell *= tight
	return _cell


func _advance(letter: String) -> float:
	if letter >= "0" and letter <= "9":
		return cell()
	return font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func width_of(words: String) -> float:
	var total := 0.0
	for letter in words:
		total += _advance(letter)
	return total


func height() -> float:
	return font.get_height(font_size)


func _draw() -> void:
	var x := 0.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x = (size.x - width_of(text)) * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x = size.x - width_of(text)
	var baseline := (size.y - height()) * 0.5 + font.get_ascent(font_size)
	var spots := []
	for letter in text:
		var step := _advance(letter)
		var own := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		spots.append([letter, Vector2(x + (step - own) * 0.5, baseline)])
		x += step
	if drop > 0.0:
		for spot in spots:
			if outline > 0:
				draw_string_outline(font, spot[1] + Vector2(0, drop), spot[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Style.SHADOW)
			draw_string(font, spot[1] + Vector2(0, drop), spot[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Style.SHADOW)
	if outline > 0:
		for spot in spots:
			draw_string_outline(font, spot[1], spot[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, outline_colour)
	for spot in spots:
		draw_string(font, spot[1], spot[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
