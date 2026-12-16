extends Control
## HUD module: the results screen. The score counts up, the place on the list pops in, and the high
## score table shows the team of this round in gold.

const Style := preload("res://hud/hud_style.gd")
const Icon := preload("res://hud/hud_icon.gd")
const Digits := preload("res://hud/hud_digits.gd")
const Led := preload("res://hud/hud_led.gd")

const COUNT_SECONDS := 1.4  # Time the score takes to count up.
const LEFT := 510.0  # Middle of the left column.
const SIGN_SIZE := Vector2(840, 156)
const SIGN_TOP := 92.0
const LED_CELLS := Vector2i(110, 20)
const LED_PITCH := 6.0
const LED_CAPS := [13, 10, 7]  # Cap heights in LED rows to try for the team name.
const TABLE_AT := Vector2(1010, 84)
const TABLE_WIDTH := 838.0
const ROW := 70.0
const MEDALS := [Style.GOLD, Style.SILVER, Style.BRONZE]
const CONFETTI := [Color("ff3b4e"), Color("ffd23f"), Color("35c46f"), Color("ffffff"), Color("4fb7ff")]

var game: Node
var hud: Dictionary
var content: Control
var score_digits: Control
var score_unit: Label
var timeline: Tween
var prompt: Control
var prompt_key: Control


func setup(main: Node) -> void:
	game = main
	hud = main.hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	content = Style.group()
	add_child(content)
	main.pad.changed.connect(_show_key)


## Called when a round ends. Builds the screen from the state of the game.
func open() -> void:
	for child in content.get_children():
		child.queue_free()
	if timeline:
		timeline.kill()
	var rules: Rules = game.rules
	var scores: Array = game.high_scores
	var place := -1
	for i in scores.size():
		if scores[i]["team"] == game.team:
			place = i

	var board := _build_sign()
	_build_score()
	var facts := _build_facts(rules, place)
	var table := _build_table(scores, place)
	_build_prompt()
	var confetti := _build_confetti(place)

	timeline = create_tween().set_parallel()
	board.position.y = SIGN_TOP - 60.0
	timeline.tween_property(board, "position:y", SIGN_TOP, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	table.position.x = TABLE_AT.x + 70.0
	table.modulate.a = 0.0
	timeline.tween_property(table, "position:x", TABLE_AT.x, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	timeline.tween_property(table, "modulate:a", 1.0, 0.25)
	_show_count(0.0)
	timeline.tween_method(_show_count, 0.0, float(rules.score), COUNT_SECONDS).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT).set_delay(0.15)
	facts.modulate.a = 0.0
	facts.scale = Vector2(0.7, 0.7)
	prompt.modulate.a = 0.0
	# When the count is done: the score bumps, the place and the facts pop in, and confetti falls for the top three.
	var after := COUNT_SECONDS + 0.15
	timeline.tween_property(score_digits, "scale", Vector2(1.12, 1.12), 0.1).set_delay(after)
	timeline.tween_property(score_digits, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(after + 0.1)
	timeline.tween_property(facts, "modulate:a", 1.0, 0.15).set_delay(after)
	timeline.tween_property(facts, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(after)
	timeline.tween_property(prompt, "modulate:a", 1.0, 0.4).set_delay(after + 0.4)
	if confetti != null:
		timeline.tween_callback(func(): confetti.emitting = true).set_delay(after)


func _show_count(points: float) -> void:
	score_digits.text = str(roundi(points))


## The destination display of the bus, with the team as the destination.
func _build_sign() -> Control:
	var board := Style.group(Vector2(LEFT - SIGN_SIZE.x * 0.5, SIGN_TOP), SIGN_SIZE)
	content.add_child(board)
	var housing := Style.flat(Color("050609"), 26, Color("3b4770"), 4)
	housing.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	housing.shadow_size = 22
	housing.shadow_offset = Vector2(0, 8)
	board.add_child(Style.box(Vector2.ZERO, SIGN_SIZE, housing))
	var badge := Style.line_badge(84.0)
	badge.position = Vector2(22, (SIGN_SIZE.y - 84.0) * 0.5)
	board.add_child(badge)
	var led := Led.new()
	led.setup(LED_CELLS, LED_PITCH)
	led.position = Vector2(SIGN_SIZE.x - led.size.x - 18.0, (SIGN_SIZE.y - led.size.y) * 0.5)
	board.add_child(led)
	led.show_text(game.team, LED_CAPS)
	return board


func _build_score() -> void:
	score_digits = Digits.make(236, Style.GOLD, 20, HORIZONTAL_ALIGNMENT_CENTER)
	score_digits.drop = 9.0
	score_digits.position = Vector2(LEFT - 480.0, 262)
	score_digits.size = Vector2(960, 270)
	score_digits.pivot_offset = score_digits.size * 0.5
	content.add_child(score_digits)
	score_unit = Style.label("poeng", Style.bold(), 54, Style.SNOW, 12)
	Style.drop_shadow(score_unit, 5)
	score_unit.position = Vector2(LEFT - 480.0, 512)
	score_unit.size = Vector2(960, 70)
	score_unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(score_unit)


## The place on the list as a medal, then "%d passasjerer, %d krasj" as two tiles.
func _build_facts(rules: Rules, place: int) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.position = Vector2(LEFT - 480.0, 628)
	row.size = Vector2(960, 96)
	row.pivot_offset = row.size * 0.5
	content.add_child(row)
	if place >= 0:
		var metal: Color = MEDALS[place] if place < MEDALS.size() else Style.PANEL_SOLID
		var words := Style.INK if place < MEDALS.size() else Style.SNOW
		var medal := _tile(row, metal, Style.EDGE if place >= MEDALS.size() else Color.TRANSPARENT)
		medal.add_child(Icon.make("medal", 58, words))
		medal.add_child(Style.label("%d." % (place + 1), Style.display(), 64, words))
	var people := _tile(row, Style.PANEL, Style.EDGE)
	people.add_child(Icon.make("person", 46, Style.GOLD))
	people.add_child(Style.label("%d passasjerer" % rules.passengers, Style.bold(), 38))
	var crashes := _tile(row, Style.PANEL, Style.EDGE)
	crashes.add_child(Icon.make("burst", 50, Style.RED))
	crashes.add_child(Style.label("%d krasj" % rules.crashes, Style.bold(), 38))
	return row


func _tile(row: HBoxContainer, colour: Color, edge: Color) -> HBoxContainer:
	var tile := PanelContainer.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := Style.panel(24, colour, edge)
	if edge.a <= 0.0:
		style.set_border_width_all(0)
	style.content_margin_left = 26
	style.content_margin_right = 30
	style.content_margin_top = 10
	style.content_margin_bottom = 12
	tile.add_theme_stylebox_override("panel", style)
	tile.custom_minimum_size.y = 96
	row.add_child(tile)
	var inside := HBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 14)
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	tile.add_child(inside)
	return inside


## The high score list as a table: place, team, vehicle, points.
func _build_table(scores: Array, place: int) -> Control:
	var height := 104.0 + maxi(scores.size(), 1) * ROW + 26.0
	var table := Style.box(TABLE_AT, Vector2(TABLE_WIDTH, height), Style.panel(30))
	content.add_child(table)
	var heading := Style.label("TOPPLISTE", Style.display(), 50, Style.GOLD)
	heading.position = Vector2(38, 22)
	table.add_child(heading)
	for i in scores.size():
		var entry: Dictionary = scores[i]
		var own := i == place
		var ink := Style.INK if own else Style.SNOW
		var row := Style.group(Vector2(0, 104.0 + i * ROW), Vector2(TABLE_WIDTH, ROW))
		table.add_child(row)
		if own:
			row.add_child(Style.box(Vector2(16, 3), Vector2(TABLE_WIDTH - 32.0, ROW - 6.0), Style.flat(Style.GOLD, 18)))
		elif i % 2 == 1:
			row.add_child(Style.box(Vector2(16, 3), Vector2(TABLE_WIDTH - 32.0, ROW - 6.0), Style.flat(Color(1.0, 1.0, 1.0, 0.045), 18)))
		var number := Style.label("%d." % (i + 1), Style.display(), 40, ink if own else (MEDALS[i] if i < MEDALS.size() else Style.MUTED))
		number.position = Vector2(26, 8)
		number.size = Vector2(70, 54)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(number)
		var team := Style.label(entry["team"], Style.bold(), 36, ink)
		team.position = Vector2(118, 11)
		team.size = Vector2(370, 50)
		team.clip_text = true
		team.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(team)
		var ride := Style.label(entry.get("vehicle", ""), Style.text(), 27, Color(Style.INK, 0.75) if own else Style.MUTED)
		ride.position = Vector2(500, 18)
		ride.size = Vector2(170, 40)
		row.add_child(ride)
		var points := Digits.make(44, ink, 0, HORIZONTAL_ALIGNMENT_RIGHT)
		points.position = Vector2(TABLE_WIDTH - 36.0 - 160.0, 6)
		points.size = Vector2(160, 58)
		points.text = str(int(entry["score"]))
		row.add_child(points)
		# The rows come in one after the other.
		row.modulate.a = 0.0
		var slide := row.create_tween()
		slide.tween_interval(0.12 + i * 0.045)
		slide.tween_property(row, "modulate:a", 1.0, 0.2)
	return table


## "Trykk Enter for neste lag", with the key as a picture.
func _build_prompt() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.position = Vector2(LEFT - 480.0, 800)
	row.size = Vector2(960, 60)
	content.add_child(row)
	var before := Style.label("Trykk", Style.bold(), 38, Style.SNOW, 10)
	Style.drop_shadow(before, 4)
	row.add_child(before)
	prompt_key = Style.row(0)
	row.add_child(prompt_key)
	_show_key()
	var after := Style.label("for neste lag", Style.bold(), 38, Style.SNOW, 10)
	Style.drop_shadow(after, 4)
	row.add_child(after)
	prompt = row


func _show_key() -> void:
	if not is_instance_valid(prompt_key):
		return
	for child in prompt_key.get_children():
		child.queue_free()
	prompt_key.add_child(game.pad.cap("a", 54.0) if game.pad.active else Style.keycap("Enter", 54.0))


func _build_confetti(place: int) -> CPUParticles2D:
	if place < 0 or place >= MEDALS.size():
		return null
	var confetti := CPUParticles2D.new()
	confetti.position = Vector2(960, -30)
	confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	confetti.emission_rect_extents = Vector2(940, 10)
	confetti.amount = 220 if place == 0 else 110
	confetti.lifetime = 4.0
	confetti.one_shot = true
	confetti.explosiveness = 0.7
	confetti.emitting = false
	confetti.direction = Vector2(0, 1)
	confetti.spread = 50.0
	confetti.gravity = Vector2(0, 260)
	confetti.initial_velocity_min = 60.0
	confetti.initial_velocity_max = 380.0
	confetti.angular_velocity_min = -400.0
	confetti.angular_velocity_max = 400.0
	confetti.scale_amount_min = 9.0
	confetti.scale_amount_max = 18.0
	var colours := Gradient.new()
	colours.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colours.colors = PackedColorArray(CONFETTI)
	colours.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	confetti.color_initial_ramp = colours
	content.add_child(confetti)
	return confetti
