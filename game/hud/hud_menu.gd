extends Control
## HUD module: the title screen. The logo is the destination display of a bus with snow on it. The
## street view fills the space between the panels.

const Style := preload("res://hud/hud_style.gd")
const Icon := preload("res://hud/hud_icon.gd")
const Digits := preload("res://hud/hud_digits.gd")
const Led := preload("res://hud/hud_led.gd")

const SIGN_SIZE := Vector2(1040, 216)
const SIGN_TOP := 84.0
const LED_CELLS := Vector2i(102, 20)
const LED_PITCH := 8.0
const LED_CAPS := [15, 12, 9]  # Cap heights in LED rows to try for the title.
const CARD_BOTTOM := 944.0
const CARD_WIDTH := 590.0
const SIDE := 56.0
const NAME_SIZE := Vector2(560, 104)
const INTRO_SECONDS := 0.4
const HELP_ROW := 54.0
# Snow on the sign. Depth of the snow, and the drips: x as a share of the width, width, length.
const SNOW_DEPTH := 34.0
const SNOW_DRIPS := [[0.055, 22, 34], [0.2, 16, 22], [0.335, 22, 40], [0.5, 16, 20], [0.71, 20, 36], [0.86, 16, 24], [0.95, 20, 30]]
const SNOW_WHITE := Color("fbfdff")
const SNOW_SHADE := Color("c3d3f5")
# The wording of the help text, split into rows: keys, then what they do.
const TAGLINE := "Stopp på holdeplassene og hent passasjerer.\nKjør rent for å bygge opp rekka."
const HELP := [
	[["W", "A", "S", "D"], "eller  piltaster"],
	[["Mellomrom"], "+ styring: drift"],
	[["H"], "tut", ["Esc"], "avbryt"],
	[["R"], "tilbake på veien"],
	[["F2"], "lyd", ["F3"], "musikk"],
]
# On a gamepad the keys are the button names of game/gamepad.gd.
const PAD_HELP := [
	[["rt"], "gass", ["lt"], "brems"],
	[["left", "right"], "stikke: styring"],
	[["a"], "+ styring: drift"],
	[["x"], "tut", ["back"], "avbryt"],
	[["y"], "tilbake på veien"],
]
const TIP := "Hold driften lenge for turbo, og slipp med nesa mot veien!"
const MEDALS := [Style.GOLD, Style.SILVER, Style.BRONZE]

var game: Node
var hud: Dictionary
var sign_board: Control
var led: Control
var brand: Control
var brand_text := ""
var tagline: Label
var help_card: Panel
var help_rows: Control
var name_keys: VBoxContainer
var top_card: Panel
var top_rows: Control
var name_row: Control
var intro: Tween


func setup(main: Node) -> void:
	game = main
	hud = main.hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_sign()
	_build_help()
	_build_top()
	_build_name()
	_show_keys()
	main.pad.changed.connect(_show_keys)


## Called every time the title screen comes up.
func open() -> void:
	_fill_top()
	if intro:
		intro.kill()
	intro = create_tween().set_parallel()
	sign_board.position.y = SIGN_TOP - 70.0
	intro.tween_property(sign_board, "position:y", SIGN_TOP, INTRO_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for part in [[help_card, SIDE - 60.0, SIDE], [top_card, 1920.0 - SIDE - CARD_WIDTH + 60.0, 1920.0 - SIDE - CARD_WIDTH]]:
		part[0].position.x = part[1]
		part[0].modulate.a = 0.0
		intro.tween_property(part[0], "position:x", part[2], INTRO_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		intro.tween_property(part[0], "modulate:a", 1.0, INTRO_SECONDS * 0.7)
	for part in [brand, tagline, name_row]:
		part.modulate.a = 0.0
		intro.tween_property(part, "modulate:a", 1.0, INTRO_SECONDS)


## The title and the name of the company come from the game. Shown when they change.
func refresh(title: String, subtitle: String) -> void:
	led.show_text(title, LED_CAPS)
	if subtitle != brand_text:
		brand_text = subtitle
		_fill_brand()


func _build_sign() -> void:
	sign_board = Style.group(Vector2(960.0 - SIGN_SIZE.x * 0.5, SIGN_TOP), SIGN_SIZE)
	add_child(sign_board)
	var housing := Style.flat(Color("050609"), 30, Color("3b4770"), 5)
	housing.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	housing.shadow_size = 26
	housing.shadow_offset = Vector2(0, 10)
	sign_board.add_child(Style.box(Vector2.ZERO, SIGN_SIZE, housing))
	var badge := Style.line_badge(104.0)
	badge.position = Vector2(30, (SIGN_SIZE.y - 104.0) * 0.5 + 6.0)
	sign_board.add_child(badge)
	led = Led.new()
	led.setup(LED_CELLS, LED_PITCH)
	led.position = Vector2(SIGN_SIZE.x - led.size.x - 26.0, (SIGN_SIZE.y - led.size.y) * 0.5 + 6.0)
	sign_board.add_child(led)
	var snow := Style.group(Vector2.ZERO, SIGN_SIZE)
	snow.draw.connect(_draw_snow.bind(snow))
	sign_board.add_child(snow)
	brand = Style.group(Vector2(0, SIGN_TOP + SIGN_SIZE.y + 22.0), Vector2(1920, 60))
	add_child(brand)
	tagline = Style.label(TAGLINE, Style.bold(), 38, Style.SNOW, 10)
	Style.drop_shadow(tagline, 4)
	tagline.position = Vector2(0, SIGN_TOP + SIGN_SIZE.y + 104.0)
	tagline.size = Vector2(1920, 100)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(tagline)


func _draw_snow(snow: Control) -> void:
	var left := -14.0
	var right := SIGN_SIZE.x + 14.0
	for layer in 2:  # A blue shade first, then the snow a little higher.
		var colour := SNOW_SHADE if layer == 0 else SNOW_WHITE
		var down := 6.0 if layer == 0 else 0.0
		# The top of the snow is a soft wave that rounds off at both ends.
		var bank := PackedVector2Array()
		var x := left
		while x <= right:
			var ends := pow(sin((x - left) / (right - left) * PI), 0.3)
			var rise := SNOW_DEPTH + 12.0 * sin(x * 0.0115 + 0.7) + 7.0 * sin(x * 0.031 + 2.1) + 4.0 * sin(x * 0.071 + 4.0)
			bank.append(Vector2(x, 4.0 - rise * ends + down))
			x += 6.0
		bank.append(Vector2(right, 4.0 + down))
		bank.append(Vector2(right - 6.0, 13.0 + down))
		bank.append(Vector2(left + 6.0, 13.0 + down))
		bank.append(Vector2(left, 4.0 + down))
		Style.fill(snow, bank, colour)
		for drip in SNOW_DRIPS:
			var width: float = drip[1]
			snow.draw_style_box(Style.flat(colour, int(width * 0.5)), Rect2(drip[0] * SIGN_SIZE.x - width * 0.5, down, width, drip[2]))


## "Agder Kaos Trafikk" as a transit brand, with the middle word out of line.
func _fill_brand() -> void:
	for child in brand.get_children():
		child.queue_free()
	var row := Style.row(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	brand.add_child(row)
	var roundel := Icon.make("stop", 46, Style.GOLD)
	roundel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(roundel)
	var parts := brand_text.split(" ")
	for i in parts.size():
		var odd := parts.size() == 3 and i == 1
		var word := Style.label(parts[i].to_upper(), Style.spaced(Style.bold(), 5), 42, Style.GOLD if odd else Style.SNOW, 10)
		Style.drop_shadow(word, 4)
		if odd:
			# The word sits in a box of its own, so the row does not undo the tilt.
			var holder := Style.group()
			row.add_child(holder)
			holder.add_child(word)
			var extent := word.get_minimum_size()  # Known only inside the tree.
			holder.custom_minimum_size = extent
			word.pivot_offset = extent * 0.5
			word.rotation = deg_to_rad(-7.0)
			word.position.y = -3.0
		else:
			row.add_child(word)


func _build_help() -> void:
	var height := 30.0 + HELP.size() * HELP_ROW + 96.0
	help_card = Style.box(Vector2(SIDE, CARD_BOTTOM - height), Vector2(CARD_WIDTH, height), Style.panel(26))
	add_child(help_card)
	help_rows = Style.group()
	help_card.add_child(help_rows)
	var bolt := Icon.make("bolt", 42, Style.GOLD)
	bolt.position = Vector2(34, height - 94.0)
	help_card.add_child(bolt)
	var tip := Style.label(TIP, Style.text(), 28, Style.GOLD)
	tip.position = Vector2(90, height - 108.0)
	tip.size = Vector2(CARD_WIDTH - 90.0 - 28.0, 80)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	help_card.add_child(tip)


func _build_top() -> void:
	top_card = Style.box(Vector2(1920.0 - SIDE - CARD_WIDTH, CARD_BOTTOM - 340.0), Vector2(CARD_WIDTH, 340), Style.panel(26))
	add_child(top_card)
	var heading := Style.label("TOPPLISTE", Style.display(), 42, Style.GOLD)
	heading.position = Vector2(32, 20)
	top_card.add_child(heading)
	top_rows = Style.group(Vector2(0, 84))
	top_card.add_child(top_rows)


func _fill_top() -> void:
	for child in top_rows.get_children():
		child.queue_free()
	var scores: Array = game.high_scores
	top_card.visible = not scores.is_empty()
	var count := mini(3, scores.size())
	for i in count:
		var entry: Dictionary = scores[i]
		var row := Style.group(Vector2(0, i * 80.0), Vector2(CARD_WIDTH, 72))
		top_rows.add_child(row)
		var medal := Style.box(Vector2(30, 10), Vector2(52, 52), Style.flat(MEDALS[i], 26))
		row.add_child(medal)
		var place := Style.label(str(i + 1), Style.display(), 34, Style.INK)
		place.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		place.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		medal.add_child(place)
		var vehicle: String = entry.get("vehicle", "")
		var team := Style.label(entry["team"], Style.bold(), 34)
		team.position = Vector2(100, 2 if vehicle != "" else 14)
		team.size = Vector2(CARD_WIDTH - 100.0 - 170.0, 44)
		team.clip_text = true
		team.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(team)
		if vehicle != "":
			var ride := Style.label(vehicle, Style.text(), 24, Style.MUTED)
			ride.position = Vector2(100, 40)
			row.add_child(ride)
		var points := Digits.make(42, MEDALS[i], 0, HORIZONTAL_ALIGNMENT_RIGHT)
		points.position = Vector2(CARD_WIDTH - 32.0 - 180.0, 8)
		points.size = Vector2(180, 56)
		points.text = str(int(entry["score"]))
		row.add_child(points)
	var height := 84.0 + count * 80.0 + 16.0
	top_card.size.y = height
	top_card.position.y = CARD_BOTTOM - height


func _build_name() -> void:
	name_row = Style.group(Vector2(960.0 - NAME_SIZE.x * 0.5, CARD_BOTTOM - NAME_SIZE.y - 64.0), NAME_SIZE)
	add_child(name_row)
	var name_box := LineEdit.new()
	name_box.size = NAME_SIZE
	name_box.custom_minimum_size = NAME_SIZE
	name_box.max_length = 20
	name_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_box.placeholder_text = "Lagnavn"
	name_box.context_menu_enabled = false
	name_box.add_theme_font_override("font", Style.display())
	name_box.add_theme_font_size_override("font_size", 48)
	name_box.add_theme_color_override("font_color", Style.SNOW)
	name_box.add_theme_color_override("font_placeholder_color", Color(Style.MUTED, 0.7))
	name_box.add_theme_color_override("caret_color", Style.GOLD)
	name_box.add_theme_constant_override("caret_width", 4)
	var field := Style.panel(28, Color(0.031, 0.051, 0.118, 0.94), Style.GOLD)
	field.set_border_width_all(4)
	field.content_margin_left = 24
	field.content_margin_right = 24
	name_box.add_theme_stylebox_override("normal", field)
	name_box.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	name_row.add_child(name_box)
	hud["name"] = name_box
	name_keys = VBoxContainer.new()
	name_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_keys.position = Vector2(0, NAME_SIZE.y + 14.0)
	name_keys.size.x = NAME_SIZE.x
	name_box.add_child(name_keys)


## The help text and the keys under the name box, for the keyboard or the gamepad.
func _show_keys() -> void:
	for child in help_rows.get_children() + name_keys.get_children():
		child.queue_free()
	var pad: bool = game.pad.active
	var help: Array = PAD_HELP if pad else HELP
	for i in help.size():
		var row := _key_row(help[i], 50.0, 31, 18.0)
		row.position = Vector2(32, 30.0 + i * HELP_ROW)
		help_rows.add_child(row)
	# How to write the name and send it, as pictures under the box.
	for parts in ([[["up", "down"], "bokstav", ["right"], "neste", ["left"], "slett"], [["x"], "tilfeldig navn", ["a"], "klar"]] if pad else [[["Enter"]]]):
		var row := _key_row(parts, 44.0 if pad else 50.0, 26, 8.0)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		name_keys.add_child(row)


func _key_row(parts: Array, height: float, font_size: int, gap: float) -> HBoxContainer:
	var row := Style.row(10)
	for part in parts:
		if part is Array:
			for key in part:
				if key in ["left", "right", "up", "down"]:
					row.add_child(Style.keycap("", height, key))
				else:
					row.add_child(game.pad.cap(key, height) if game.pad.active else Style.keycap(key, height))
		else:
			row.add_child(Style.label(part, Style.text(), font_size))
			row.add_child(Style.spacer(gap))
	return row


## Two strings support the destination board. The drawn lights stay crisp
## regardless of the glow or resolution chosen for the 3D scene.
func _draw() -> void:
	var bulbs := [Color("ff5279"), Style.GOLD, Color("51e5c3"), Color("8cb1ff")]
	for side in [1, -1]:
		var start := 0 if side == 1 else 1920
		var previous := Vector2(start, 31)
		for k in range(1, 13):
			var t := k / 12.0
			var at := Vector2(start + side * t * 472, 31.0 + t * 70.0 + t * (1.0 - t) * 470.0)
			draw_line(previous, at, Style.INK, 9, true)
			draw_line(previous - Vector2.UP * 2, at - Vector2.UP * 2, Color("506282"), 2, true)
			previous = at
			if k >= 11:
				continue
			var colour: Color = bulbs[(k + side + 1) % 4]
			var centre := at + Vector2.DOWN * 21
			draw_line(at, centre, Style.INK, 10, true)
			for halo in [34, 24, 17]:
				draw_circle(centre, halo, Color(colour, 0.13))
			draw_circle(centre, 11, colour, true, -1, true)
			draw_circle(centre - Vector2(2, 3), 5, Color.WHITE, true, -1, true)
			if k in [3, 8]:
				var drop := at + Vector2.DOWN * (142 if k == 3 else 91)
				draw_line(centre + Vector2.DOWN * 11, drop, Style.GOLD, 2, true)
				Icon.paint(self, "star", Rect2(drop - Vector2.ONE * 35, Vector2.ONE * 70), Style.GOLD)
				Icon.paint(self, "star", Rect2(drop - Vector2.ONE * 21, Vector2.ONE * 42), Style.SNOW)
