extends Control
## HUD module: everything on screen while a team drives. It reads the state of the game each frame
## and never writes to it. Sizes are for the 1920x1080 canvas.

const Style := preload("res://hud/hud_style.gd")
const Icon := preload("res://hud/hud_icon.gd")
const Digits := preload("res://hud/hud_digits.gd")
const Led := preload("res://hud/hud_led.gd")

var pin := preload("res://hud/hud_stop.gd").new()

const MARGIN := 36.0
const TOP := 28.0
const SCORE_SIZE := Vector2(430, 150)
const CLOCK_SIZE := Vector2(300, 122)
const STOP_SIZE := Vector2(512, 236)
const LED_CELLS := Vector2i(156, 32)  # LEDs of the next stop display.
const LED_PITCH := 3.0  # 3 px at 1080p and 2 px at 720p: a whole number of pixels per LED at both.
const LED_CAPS := [15, 12, 10]  # Cap heights in LED rows to try for a stop name. The last one may wrap.
const CHIP_HEIGHT := 52.0
const CHIP_GAP := 10.0
const GAUGE_SIZE := 250.0
const GAUGE_MAX := 200.0  # km/t at the end of the dial.
const GAUGE_FROM := 140.0  # Degrees. 0 points right, 90 points down.
const GAUGE_SWEEP := 260.0
const SCORE_ROLL := 8.0  # How fast the score on screen catches up with the real score.
const POP_AT := Vector2(MARGIN + SCORE_SIZE.x + 16.0, TOP + 62.0)  # Where a "+120" starts.
const FLASH_Y := 172.0  # Below the clock, above the road.
const FLASH_HEIGHT := 84.0
const FLASH_ROOM := 780.0  # Widest banner that stays clear of the next stop panel. A wider one shrinks.
const FLASH_HOLD := 0.9
const FLASH_FADE := 0.5
const LAST_SECONDS := 10.0  # The clock turns red.
const METER_Y := 838.0
const HOLD_Y := 880.0
const BRAKE_Y := 690.0
const STREAK_COLOURS := [Style.MUTED, Style.MUTED, Style.GOLD, Style.ORANGE, Color("ff6a3d"), Style.RED]

var game: Node
var hud: Dictionary

var team_label: Label
var score_digits: Control
var score_unit: Label
var score_seen := 0
var score_shown := 0.0
var pops: Control

var clock_panel: Panel
var clock_style: StyleBoxFlat
var clock_icon: Control
var clock_digits: Control
var clock_track: Panel
var clock_fill: Panel
var clock_fill_style: StyleBoxFlat
var clock_hurry := false
var time_seen := -1.0

var chips := []  # {root, body, fill, width, on}
var streak_chip: Dictionary
var streak_icon: Control
var streak_count: Label
var streak_seen := 0
var signs := preload("res://course/signs.gd").new()
var pass_chip: Dictionary
var express_chip: Dictionary
var double_chip: Dictionary
var turbo_chip: Dictionary
var boost_full := 0.0
var boost_last := 0.0

var next_led: Control
var next_distance: Label
var km_label: Label
var strip: Control
var strip_key := []
var offset := 0.0
var next_stop := {}

var gauge: Control
var speed_digits: Control
var speed_home := Vector2.ZERO
var flame: Control
var needle := 0.0
var needle_drawn := -1.0
var boosting := false

var meter_name: Label
var meter_level := -1
var meter_frame: StyleBoxFlat
var meter_zones := []
var marker_edge := Style.flat(Style.INK, 7)
var marker_fill := Style.flat(Color.WHITE, 4)
var hold_caption: Label
var brake_plate: Control
var brake_label: Label
var brake_frame: ColorRect

var banner: Control
var ribbon: Panel
var ribbon_style: StyleBoxFlat
var flash_title: Label
var flash_points: Label
var flash_tag: Panel
var flash_tag_label: Label
var flash_tween: Tween
var points_pattern := RegEx.create_from_string("^(.*?)\\s\\s([+-]\\d+)(?:\\s\\s\\((x\\d+)\\))?$")

var count_label: Label
var count_seen := 0
var lamps: Control
var lamps_lit := 0
var lamps_go := false
var lamps_tween: Tween


func setup(main: Node) -> void:
	game = main
	hud = main.hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var action := preload("res://hud/action_fx.gd").new()
	add_child(action)
	action.setup(main)
	hud["action"] = action
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pin)
	signs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	signs.game = game
	add_child(signs)
	_build_score()
	_build_chips()
	_build_clock()
	_build_next()
	_build_map()
	_build_gauge()
	_build_centre()
	_build_flash()
	_build_countdown()
	for key in ["score", "status", "clock", "speed", "flash", "hint"]:
		# The game writes its text lines to these labels. This display shows the same facts in its own nodes.
		var plain := Style.label("", Style.text(), 32)
		plain.visible = false
		add_child(plain)
		hud[key] = plain


## Called when a team starts a round.
func begin_round() -> void:
	team_label.text = game.team
	score_seen = 0
	score_shown = 0.0
	score_digits.text = ""
	time_seen = -1.0
	streak_seen = 0
	boost_full = 0.0
	boost_last = 0.0
	count_seen = 0
	meter_level = -1
	for pop in pops.get_children():
		pop.queue_free()
	if flash_tween:
		flash_tween.kill()
	banner.visible = false
	brake_plate.visible = false
	brake_frame.visible = false
	lamps.visible = false
	count_label.visible = false
	for chip in [double_chip, turbo_chip, pass_chip, express_chip]:
		chip["on"] = false
		chip["root"].visible = false
	update(0.0)


func update(dt: float) -> void:
	var rules: Rules = game.rules
	var bus: Bus = game.bus
	var playing: bool = game.state == game.State.PLAY
	offset = game.offset_now if playing else 0.0  # The game only tracks the offset while it plays.
	next_stop = game._next_stop() if playing else game.stops[0]
	pin.track(next_stop, game.camera)
	signs.queue_redraw()
	_update_score(rules, dt)
	_update_clock(rules)
	_update_chips(rules, bus, dt)
	_update_next()
	_update_speed(bus, dt)
	_update_centre(bus)
	_update_countdown()
	if banner.visible and hud["flash"].text == "" and playing:  # Something cleared the flash line.
		if flash_tween:
			flash_tween.kill()
		banner.visible = false


# --- Score ---

func _build_score() -> void:
	var panel := Style.box(Vector2(MARGIN, TOP), SCORE_SIZE, Style.panel())
	add_child(panel)
	var badge := Style.line_badge(36.0)
	badge.position = Vector2(20, 16)
	panel.add_child(badge)
	team_label = Style.label("", Style.bold(), 31)
	team_label.position = Vector2(badge.position.x + badge.size.x + 14.0, 13)
	team_label.size = Vector2(SCORE_SIZE.x - team_label.position.x - 18.0, 42)
	team_label.clip_text = true
	team_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(team_label)
	score_digits = Digits.make(84, Style.GOLD, 10)
	score_digits.drop = 4.0
	score_digits.position = Vector2(22, 52)
	score_digits.size = Vector2(SCORE_SIZE.x - 44.0, 92)
	score_digits.pivot_offset = Vector2(0, 46)
	panel.add_child(score_digits)
	score_unit = Style.label("poeng", Style.bold(), 32, Style.MUTED)
	var baseline: float = score_digits.position.y + (score_digits.size.y - score_digits.height()) * 0.5 + Style.display().get_ascent(84)
	score_unit.position = Vector2(score_digits.position.x, baseline - Style.bold().get_ascent(32))
	panel.add_child(score_unit)
	pops = Style.group()
	add_child(pops)


func _update_score(rules: Rules, dt: float) -> void:
	if rules.score != score_seen:
		_score_pop(rules.score - score_seen)
		score_seen = rules.score
	if score_shown != float(score_seen):
		score_shown += (float(score_seen) - score_shown) * minf(SCORE_ROLL * dt, 1.0)
		if absf(float(score_seen) - score_shown) < 0.6:
			score_shown = float(score_seen)
	var text := str(roundi(score_shown))
	if text != score_digits.text:
		score_digits.text = text
		score_unit.position.x = score_digits.position.x + score_digits.width_of(text) + 12.0


## A "+120" that rises from the score, and a short bump of the score itself.
func _score_pop(change: int) -> void:
	var gain := change > 0
	for earlier in pops.get_children():  # Two events close together: the earlier figure moves aside.
		if earlier.has_meta("score"):
			if earlier.position.x > POP_AT.x:
				earlier.queue_free()
			else:
				earlier.position.x += earlier.get_child(0).size.x + 18.0
	var holder := Style.group(POP_AT)
	holder.set_meta("score", true)
	pops.add_child(holder)
	var pop := Style.label("%+d" % change, Style.display(), 52, Style.GREEN if gain else Style.RED, 10)
	Style.drop_shadow(pop, 4)
	holder.add_child(pop)
	var rise := pop.create_tween()
	rise.tween_property(pop, "position:y", -50.0, 1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rise.parallel().tween_property(pop, "modulate:a", 0.0, 0.4).set_delay(0.6)
	rise.tween_callback(holder.queue_free)
	var bump := score_digits.create_tween()
	score_digits.scale = Vector2(1.14, 1.14) if gain else Vector2(0.9, 0.9)
	score_digits.colour = Style.GOLD if gain else Style.RED
	bump.tween_property(score_digits, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bump.tween_callback(func(): score_digits.colour = Style.GOLD)


# --- Streak and power-ups ---

func _build_chips() -> void:
	var column := Style.group(Vector2(MARGIN, TOP + SCORE_SIZE.y + 14.0))
	add_child(column)
	streak_chip = _chip(column, Style.PANEL, Style.EDGE, false)
	streak_icon = Icon.make("flame", 32, Style.MUTED)
	streak_count = Style.label("x1", Style.display(), 36, Style.MUTED)
	streak_count.custom_minimum_size.x = 50
	_fill_chip(streak_chip["body"], [streak_icon, Style.label("Rekke", Style.bold(), 28), streak_count])
	double_chip = _timed(column, Style.GOLD, "star", "2× PÅ STOPP")
	pass_chip = _timed(column, Color("ff77bb"), "heart", "REKKEVERN")
	express_chip = _timed(column, Color("54eaff"), "stop", "BREMS TIL 55 KM/T")
	turbo_chip = _timed(column, Style.ORANGE, "bolt", "TURBO")


func _chip(column: Control, colour: Color, edge: Color, timed: bool) -> Dictionary:
	var root := Style.group()
	column.add_child(root)
	var style := Style.flat(colour, int(CHIP_HEIGHT * 0.5), edge, 2)
	style.shadow_color = Style.SHADOW
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 4)
	var body := Style.box(Vector2.ZERO, Vector2(100, CHIP_HEIGHT), style)
	root.add_child(body)
	var chip := {"root": root, "body": body, "fill": null, "width": 100.0, "on": not timed}
	chips.append(chip)
	return chip


## A chip for a power-up that runs out. The bright part shrinks to the left with the time that is left.
func _timed(column: Control, colour: Color, icon: String, words: String) -> Dictionary:
	var chip := _chip(column, colour.darkened(0.72), colour, true)
	var body: Panel = chip["body"]
	_fill_chip(body, [Icon.make(icon, 30, colour), Style.label(words, Style.bold(), 28, colour)])
	var fill := Control.new()
	fill.clip_contents = true
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.size = body.size
	body.add_child(fill)
	var bright := Style.box(Vector2.ZERO, body.size, Style.flat(colour, int(CHIP_HEIGHT * 0.5)))
	fill.add_child(bright)
	_fill_chip(bright, [Icon.make(icon, 30, Style.INK), Style.label(words, Style.bold(), 28, Style.INK)])
	chip["fill"] = fill
	chip["root"].visible = false
	return chip


func _fill_chip(body: Panel, parts: Array) -> void:
	var x := 20.0
	for part in parts:
		body.add_child(part)  # A label knows its size only inside the tree.
		var extent: Vector2 = part.get_combined_minimum_size()
		part.position = Vector2(x, (CHIP_HEIGHT - extent.y) * 0.5)
		part.size = extent
		x += extent.x + 10.0
	body.size.x = x + 10.0
	body.pivot_offset = body.size * 0.5
	body.get_parent().size = body.size


func _update_chips(rules: Rules, bus: Bus, dt: float) -> void:
	var streak := maxi(rules.streak, 1)
	if streak != streak_seen:
		var grew := streak > streak_seen and streak_seen > 0
		streak_seen = streak
		streak_count.text = "x%d" % streak
		var tint: Color = STREAK_COLOURS[mini(streak, STREAK_COLOURS.size() - 1)]
		streak_count.add_theme_color_override("font_color", tint)
		streak_icon.colour = tint
		if grew:
			_pop_chip(streak_chip)
	_timed_chip(double_chip, rules.double_left, Rules.DOUBLE_SECONDS)
	_timed_chip(pass_chip, rules.pass_left, Rules.PASS_SECONDS)
	_timed_chip(express_chip, rules.express_left, Rules.EXPRESS_SECONDS)
	if bus.boost_left > boost_last + 0.05:
		boost_full = bus.boost_left
	boost_last = bus.boost_left
	_timed_chip(turbo_chip, bus.boost_left, boost_full)
	var y := 0.0  # One column under the score, so the middle of the screen stays free.
	for chip in chips:
		if not chip["root"].visible:
			continue
		var root: Control = chip["root"]
		root.position.y = y if dt <= 0.0 else lerpf(root.position.y, y, minf(dt * 14.0, 1.0))
		y += CHIP_HEIGHT + CHIP_GAP


func _timed_chip(chip: Dictionary, left: float, full: float) -> void:
	var on := left > 0.0
	if on != chip["on"]:
		chip["on"] = on
		chip["root"].visible = on
		if on:
			chip["root"].position.y = (CHIP_HEIGHT + CHIP_GAP) * 3.0  # It slides up into the column.
			_pop_chip(chip)
	if on:
		chip["fill"].size.x = chip["body"].size.x * clampf(left / maxf(full, 0.01), 0.0, 1.0)


func _pop_chip(chip: Dictionary) -> void:
	var body: Panel = chip["body"]
	body.scale = Vector2(1.25, 1.25)
	var pop := body.create_tween()
	pop.tween_property(body, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Clock ---

func _build_clock() -> void:
	clock_style = Style.panel(28)
	clock_panel = Style.box(Vector2(960.0 - CLOCK_SIZE.x * 0.5, TOP - 6.0), CLOCK_SIZE, clock_style)
	clock_panel.pivot_offset = CLOCK_SIZE * 0.5
	add_child(clock_panel)
	clock_icon = Icon.make("clock", 50, Style.SNOW)
	clock_icon.position = Vector2(28, 27)
	clock_panel.add_child(clock_icon)
	clock_digits = Digits.make(96, Style.SNOW, 0, HORIZONTAL_ALIGNMENT_CENTER)
	clock_digits.position = Vector2(86, 0)
	clock_digits.size = Vector2(CLOCK_SIZE.x - 86.0 - 22.0, 102)
	clock_panel.add_child(clock_digits)
	clock_track = Style.box(Vector2(24, CLOCK_SIZE.y - 21.0), Vector2(CLOCK_SIZE.x - 48.0, 8), Style.flat(Style.TRACK, 4))
	clock_panel.add_child(clock_track)
	clock_fill_style = Style.flat(Style.GOLD, 4)
	clock_fill = Style.box(Vector2.ZERO, clock_track.size, clock_fill_style)
	clock_track.add_child(clock_fill)


func _update_clock(rules: Rules) -> void:
	if time_seen >= 0.0 and rules.time_left > time_seen + 0.5:
		_time_pop(roundi(rules.time_left - time_seen))
	time_seen = rules.time_left
	var hurry: bool = rules.time_left <= LAST_SECONDS
	var text := str(ceili(rules.time_left))
	if text != clock_digits.text:
		clock_digits.text = text
		if hurry and game.state == game.State.PLAY:
			clock_panel.scale = Vector2(1.12, 1.12)
			var beat := clock_panel.create_tween()
			beat.tween_property(clock_panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if hurry != clock_hurry:
		clock_hurry = hurry
		clock_digits.colour = Style.RED if hurry else Style.SNOW
		clock_icon.colour = Style.RED if hurry else Style.SNOW
		clock_style.border_color = Style.RED if hurry else Style.EDGE
		clock_fill_style.bg_color = Style.RED if hurry else Style.GOLD
	clock_fill.size.x = clock_track.size.x * clampf(rules.time_left / Rules.ROUND_SECONDS, 0.0, 1.0)


## Extra seconds from a clock power-up.
func _time_pop(seconds: int) -> void:
	var pop := Style.label("%+d" % seconds, Style.display(), 56, Style.GREEN, 10)
	Style.drop_shadow(pop, 4)
	pop.position = Vector2(960.0 + CLOCK_SIZE.x * 0.5 + 18.0, TOP + 34.0)
	pops.add_child(pop)
	var rise := pop.create_tween()
	rise.tween_property(pop, "position:y", pop.position.y - 34.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rise.parallel().tween_property(pop, "modulate:a", 0.0, 0.4).set_delay(0.7)
	rise.tween_callback(pop.queue_free)


# --- Next stop ---

func _build_next() -> void:
	var panel := Style.box(Vector2(1920.0 - MARGIN - STOP_SIZE.x, TOP), STOP_SIZE, Style.panel())
	add_child(panel)
	var plate := Icon.make("stop", 34, Style.GOLD)
	plate.position = Vector2(20, 14)
	panel.add_child(plate)
	var caption := Style.label("Neste:", Style.bold(), 29, Style.MUTED)
	caption.position = Vector2(66, 11)
	panel.add_child(caption)
	next_distance = Style.label("", Style.figures(Style.bold()), 30)
	next_distance.position = Vector2(STOP_SIZE.x - 220.0, 10)
	next_distance.size = Vector2(200, 40)
	next_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(next_distance)
	var led_size := Vector2(LED_CELLS) * LED_PITCH
	var housing := Style.box(Vector2((STOP_SIZE.x - led_size.x) * 0.5 - 6.0, 58), led_size + Vector2(12, 12), Style.flat(Color("030305"), 10, Color("2a3350"), 2))
	panel.add_child(housing)
	next_led = Led.new()
	next_led.setup(LED_CELLS, LED_PITCH)
	next_led.position = Vector2(6, 6)
	housing.add_child(next_led)
	strip = Style.group(Vector2(18, 170), Vector2(STOP_SIZE.x - 36.0, 34))
	strip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	strip.draw.connect(_draw_strip)
	panel.add_child(strip)
	km_label = Style.label("", Style.figures(Style.text()), 24, Style.MUTED)
	km_label.position = Vector2(20, 202)
	km_label.size = Vector2(STOP_SIZE.x - 40.0, 30)
	km_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(km_label)


func _update_next() -> void:
	next_led.show_text(next_stop["name"], LED_CAPS)
	var gap := maxf(next_stop["along"] - offset, 0.0)
	var text := "%d m" % (roundi(gap / 10.0) * 10) if gap < 1000.0 else "%.1f km" % (gap / 1000.0)
	if text != next_distance.text:
		next_distance.text = text
	var km := "%.1f km til Sørlandssenteret" % maxf((game.curve.get_baked_length() - offset) / 1000.0, 0.0)
	if km != km_label.text:
		km_label.text = km
	var key := [game.last_served, roundi(_strip_place() * 30.0), floori(Time.get_ticks_msec() * 0.008)]
	if key != strip_key:
		strip_key = key
		strip.queue_redraw()


## Where the bus is on the line diagram: 3.5 is half way between stop 3 and stop 4.
func _strip_place() -> float:
	var stops: Array = game.stops
	for i in range(stops.size() - 1, -1, -1):
		if offset >= stops[i]["along"]:
			if i == stops.size() - 1:
				return float(i)
			var span: float = stops[i + 1]["along"] - stops[i]["along"]
			return i + clampf((offset - stops[i]["along"]) / maxf(span, 1.0), 0.0, 1.0)
	return 0.0


## The line diagram over the doors of a bus: one dot per stop.
func _draw_strip() -> void:
	var stops: Array = game.stops
	var last := stops.size() - 1
	var y := strip.size.y - 12.0
	var left := 11.0
	var step := (strip.size.x - left * 2.0) / maxf(last, 1.0)
	var place := _strip_place()
	strip.draw_line(Vector2(left, y), Vector2(left + last * step, y), Color(1.0, 1.0, 1.0, 0.25), 5.0, true)
	strip.draw_line(Vector2(left, y), Vector2(left + place * step, y), Style.GOLD.darkened(0.3), 5.0, true)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
	for i in stops.size():
		var stop: Dictionary = stops[i]
		var at := Vector2(left + i * step, y)
		var radius := 8.5 if i == last else 6.0
		var served: bool = stop["restock"] > 0.0
		if served:
			Style.dot(strip, at, radius + 1.5, Style.INK)
			Style.dot(strip, at, radius, Style.GOLD)
		elif stop["along"] < offset - game.STOP_RADIUS:  # Driven past without a stop.
			Style.dot(strip, at, radius, Color("46506e"))
			Style.dot(strip, at, radius - 2.4, Style.PANEL_SOLID)
		else:
			if is_same(stop, next_stop):
				Style.dot(strip, at, radius + 3.0 + pulse * 3.0, Color(Style.GOLD, 0.35 - pulse * 0.2))
			Style.dot(strip, at, radius, Style.SNOW)
			Style.dot(strip, at, radius - 2.6, Style.PANEL_SOLID)
	var bus_x := left + place * step
	Style.fill(strip, PackedVector2Array([Vector2(bus_x - 10.0, 0.0), Vector2(bus_x + 10.0, 0.0), Vector2(bus_x, 13.0)]), Style.SNOW)


# --- Map and speed ---

func _build_map() -> void:
	var map := Minimap.new()
	add_child(map)
	map.setup(game, game.route)
	map.position = Vector2(MARGIN, 1080.0 - MARGIN - Minimap.SIZE)
	hud["map"] = map


func _build_gauge() -> void:
	gauge = Style.group(Vector2(1920.0 - MARGIN - GAUGE_SIZE, 1080.0 - MARGIN - GAUGE_SIZE + 6.0), Vector2(GAUGE_SIZE, GAUGE_SIZE))
	gauge.draw.connect(_draw_gauge)
	add_child(gauge)
	speed_digits = Digits.make(78, Style.SNOW, 0, HORIZONTAL_ALIGNMENT_CENTER)
	speed_home = Vector2(0, GAUGE_SIZE * 0.5 - 62.0)
	speed_digits.position = speed_home
	speed_digits.size = Vector2(GAUGE_SIZE, 96)
	gauge.add_child(speed_digits)
	var unit := Style.label("km/t", Style.bold(), 27, Style.MUTED)
	unit.position = Vector2(0, GAUGE_SIZE * 0.5 + 26.0)
	unit.size = Vector2(GAUGE_SIZE, 34)
	unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gauge.add_child(unit)
	flame = Icon.make("flame", 34, Style.ORANGE)
	flame.position = Vector2(GAUGE_SIZE * 0.5 - 17.0, GAUGE_SIZE - 52.0)
	flame.visible = false
	gauge.add_child(flame)


func _update_speed(bus: Bus, dt: float) -> void:
	var kmh := absf(bus.speed * 3.6)
	var text := "%d" % kmh
	if text != speed_digits.text:
		speed_digits.text = text
	needle = kmh if dt <= 0.0 else lerpf(needle, kmh, minf(dt * 14.0, 1.0))
	var now_boosting := bus.boost_left > 0.0
	if now_boosting != boosting:
		boosting = now_boosting
		speed_digits.colour = Style.ORANGE if boosting else Style.SNOW
		flame.visible = boosting
		speed_digits.position = speed_home
		needle_drawn = -1.0
	if boosting:  # The dial trembles at turbo speed.
		var beat := Time.get_ticks_msec() / 1000.0
		speed_digits.position = speed_home + Vector2(sin(beat * 61.0), cos(beat * 47.0)) * 1.6
	if absf(needle - needle_drawn) > 0.15:
		needle_drawn = needle
		gauge.queue_redraw()


func _draw_gauge() -> void:
	var middle := Vector2(GAUGE_SIZE, GAUGE_SIZE) * 0.5
	var edge := GAUGE_SIZE * 0.5 - 6.0
	gauge.draw_circle(middle + Vector2(0, 6), edge + 3.0, Color(0.0, 0.0, 0.0, 0.22), true, -1.0, true)
	gauge.draw_circle(middle, edge, Style.PANEL, true, -1.0, true)
	gauge.draw_arc(middle, edge, 0.0, TAU, 96, Style.EDGE, 2.0, true)
	var ring := edge - 24.0
	var from := deg_to_rad(GAUGE_FROM)
	var sweep := deg_to_rad(GAUGE_SWEEP)
	var colour := Style.ORANGE if boosting else Style.GOLD
	var share := clampf(needle / GAUGE_MAX, 0.0, 1.0)
	gauge.draw_arc(middle, ring, from, from + sweep, 72, Style.TRACK, 16.0, true)
	gauge.draw_circle(middle + Vector2.from_angle(from + sweep) * ring, 8.0, Style.TRACK, true, -1.0, true)
	# Above the normal top speed only a turbo takes the bus.
	var top := Bus.MAX_SPEED * 3.6 / GAUGE_MAX
	gauge.draw_arc(middle, ring + 13.0, from + sweep * top, from + sweep, 24, Color(Style.ORANGE, 0.9), 4.0, true)
	for i in 11:
		var way := Vector2.from_angle(from + sweep * i / 10.0)
		gauge.draw_line(middle + way * (ring - 20.0), middle + way * (ring - 13.0), Color(1.0, 1.0, 1.0, 0.45), 3.0, true)
	gauge.draw_circle(middle + Vector2.from_angle(from) * ring, 8.0, colour, true, -1.0, true)
	if share > 0.003:
		gauge.draw_arc(middle, ring, from, from + sweep * share, 72, colour, 16.0, true)
	var tip := middle + Vector2.from_angle(from + sweep * share) * ring
	gauge.draw_circle(tip, 13.0, Style.INK, true, -1.0, true)
	gauge.draw_circle(tip, 10.0, Color.WHITE, true, -1.0, true)


# --- Turbo meter, boarding bar and brake warning ---

func _build_centre() -> void:
	var width: float = game.TURBO_METER_WIDTH
	var meter := Style.group(Vector2(960.0 - width * 0.5, METER_Y), Vector2(width, 30))
	meter.visible = false
	meter.draw.connect(_draw_meter)
	add_child(meter)
	hud["turbo"] = meter
	var marker := Style.group(Vector2(0, -7), Vector2(8, 44))
	marker.draw.connect(_draw_marker)
	meter.add_child(marker)
	meter_frame = Style.panel(15)
	var after: Array = Rules.TURBO_AFTER
	for level in after.size() + 1:
		var zone := StyleBoxFlat.new()
		zone.corner_radius_top_left = 12 if level == 0 else 3
		zone.corner_radius_bottom_left = 12 if level == 0 else 3
		zone.corner_radius_top_right = 12 if level == after.size() else 3
		zone.corner_radius_bottom_right = 12 if level == after.size() else 3
		meter_zones.append(zone)
	hud["turbo_marker"] = marker
	meter_name = Style.label("", Style.display(), 38, Style.SNOW, 10)
	meter_name.position = Vector2(0, -58)
	meter_name.size = Vector2(width, 48)
	meter_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter_name.pivot_offset = Vector2(width * 0.5, 24)
	meter.add_child(meter_name)

	var hold := ProgressBar.new()
	hold.position = Vector2(660, HOLD_Y)
	hold.size = Vector2(600, 30)
	hold.custom_minimum_size = hold.size
	hold.max_value = game.STOP_HOLD_SECONDS
	hold.show_percentage = false
	hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := Style.panel(15, Style.PANEL, Style.EDGE)
	hold.add_theme_stylebox_override("background", track)
	hold.add_theme_stylebox_override("fill", Style.flat(Style.GOLD, 15))
	hold.visible = false
	add_child(hold)
	hud["hold"] = hold
	hold_caption = Style.label("", Style.bold(), 34, Style.SNOW, 10)
	Style.drop_shadow(hold_caption, 3)
	hold_caption.position = Vector2(0, HOLD_Y - 54.0)
	hold_caption.size = Vector2(1920, 44)
	hold_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hold_caption)

	brake_frame = ColorRect.new()
	brake_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	brake_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var red := ShaderMaterial.new()
	red.shader = load("res://hud/hud_vignette.gdshader")
	red.set_shader_parameter("tint", Color("ff2b3d"))
	red.set_shader_parameter("middle", 0.0)
	red.set_shader_parameter("rim", 0.7)
	red.set_shader_parameter("start", 0.66)
	brake_frame.material = red
	brake_frame.visible = false
	add_child(brake_frame)
	move_child(brake_frame, 0)  # Under the panels: they stay readable.
	brake_plate = Style.group(Vector2(960.0 - 230.0, BRAKE_Y), Vector2(460, 136))
	brake_plate.pivot_offset = brake_plate.size * 0.5
	brake_plate.rotation = deg_to_rad(-3.0)
	brake_plate.visible = false
	add_child(brake_plate)
	var plate_style := Style.flat(Color("e3263a"), 30, Color.WHITE, 7)
	plate_style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	plate_style.shadow_size = 18
	plate_style.shadow_offset = Vector2(0, 8)
	brake_plate.add_child(Style.box(Vector2.ZERO, brake_plate.size, plate_style))
	brake_label = Style.label("", Style.display(), 104, Color.WHITE, 12)
	brake_label.add_theme_color_override("font_outline_color", Color("7d0f1c"))
	brake_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	brake_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brake_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brake_plate.add_child(brake_label)


func _update_centre(bus: Bus) -> void:
	var hint: String = hud["hint"].text
	var brake := hint == "BREMS!"
	if brake != brake_plate.visible:
		brake_plate.visible = brake
		brake_frame.visible = brake
		if brake:
			brake_label.text = hint
	if brake:
		var beat := sin(Time.get_ticks_msec() / 1000.0 * 16.0)
		brake_plate.scale = Vector2.ONE * (1.04 + beat * 0.05)
		brake_frame.material.set_shader_parameter("strength", 0.75 + beat * 0.25)
	var caption := "" if brake else hint
	if caption != hold_caption.text:
		hold_caption.text = caption
	var meter: Control = hud["turbo"]
	if meter.visible:
		meter.queue_redraw()
		var level := Rules.turbo_level(bus.drift_time)
		if level != meter_level:
			meter_level = level
			meter_name.text = game.TURBO_NAMES[level]
			meter_name.add_theme_color_override("font_color", game.TURBO_COLOURS[level])
			meter_name.scale = Vector2(1.3, 1.3)
			var pop := meter_name.create_tween()
			pop.tween_property(meter_name, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		meter_level = -1


## Three zones, one per turbo level. A zone lights up when the drift has reached it.
func _draw_meter() -> void:
	var meter: Control = hud["turbo"]
	var width: float = meter.size.x
	var reached: float = hud["turbo_marker"].position.x + 4.0
	meter.draw_style_box(meter_frame, Rect2(-6, -6, width + 12.0, meter.size.y + 12.0))
	var after: Array = Rules.TURBO_AFTER
	var seconds: float = game.TURBO_METER_SECONDS
	for level in after.size() + 1:
		var from: float = 0.0 if level == 0 else after[level - 1] / seconds * width
		var to: float = after[level] / seconds * width if level < after.size() else width
		var colour: Color = game.TURBO_COLOURS[level]
		var zone: StyleBoxFlat = meter_zones[level]
		zone.bg_color = colour if reached >= from else Color(colour, 0.3)
		meter.draw_style_box(zone, Rect2(from + 2.0, 2.0, to - from - 4.0, meter.size.y - 4.0))


func _draw_marker() -> void:
	var marker: Control = hud["turbo_marker"]
	marker.draw_style_box(marker_edge, Rect2(-5, -3, 18, 50))
	marker.draw_style_box(marker_fill, Rect2(-1, 0, 10, 44))


# --- Events ---

func _build_flash() -> void:
	banner = Style.group(Vector2(960, FLASH_Y))
	banner.visible = false
	add_child(banner)
	ribbon_style = Style.panel(18)
	ribbon_style.set_border_width_all(4)
	ribbon_style.skew = Vector2(0.22, 0.0)
	ribbon = Style.box(Vector2.ZERO, Vector2(100, FLASH_HEIGHT), ribbon_style)
	banner.add_child(ribbon)
	flash_title = Style.label("", Style.display(), 48, Style.SNOW, 8)
	banner.add_child(flash_title)
	flash_points = Style.label("", Style.display(), 66, Style.GOLD, 10)
	banner.add_child(flash_points)
	flash_tag = Style.box(Vector2.ZERO, Vector2(74, 50), Style.flat(Color(1.0, 1.0, 1.0, 0.1), 14, Style.GOLD, 3))
	banner.add_child(flash_tag)
	flash_tag_label = Style.label("", Style.display(), 34, Style.GOLD)
	flash_tag_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flash_tag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	flash_tag.add_child(flash_tag_label)


## The event line. Points at the end of the text ("Krasj!  -50") get their own big figure.
func flash(text: String, colour: Color) -> void:
	var found := points_pattern.search(text)
	var title := text
	var points := ""
	var tag := ""
	if found:
		title = found.get_string(1)
		points = found.get_string(2)
		tag = found.get_string(3)
	flash_title.text = title
	flash_title.add_theme_color_override("font_color", Style.SNOW if points != "" else colour)
	flash_points.text = points
	flash_points.visible = points != ""
	flash_points.add_theme_color_override("font_color", colour)
	flash_tag.visible = tag != ""
	flash_tag_label.text = tag
	ribbon_style.border_color = colour
	var parts := [flash_title]
	if points != "":
		parts.append(flash_points)
	if tag != "":
		parts.append(flash_tag)
	var widths := []
	var total := 0.0
	for part in parts:
		var extent: Vector2 = part.size if part == flash_tag else part.get_minimum_size()
		widths.append(extent)
		total += extent.x
	total += 22.0 * (parts.size() - 1)
	var x := -total * 0.5
	for i in parts.size():
		parts[i].position = Vector2(x, (FLASH_HEIGHT - widths[i].y) * 0.5 - (2.0 if parts[i] != flash_tag else 0.0))
		parts[i].size = widths[i]
		x += widths[i].x + 22.0
	ribbon.position = Vector2(-total * 0.5 - 46.0, 0)
	ribbon.size = Vector2(total + 92.0, FLASH_HEIGHT)
	banner.pivot_offset = Vector2(0, FLASH_HEIGHT * 0.5)
	banner.visible = true
	banner.modulate.a = 1.0
	var fit := Vector2.ONE * minf(1.0, FLASH_ROOM / ribbon.size.x)
	banner.scale = fit * 1.25
	if flash_tween:
		flash_tween.kill()
	flash_tween = create_tween()
	flash_tween.tween_property(banner, "scale", fit, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flash_tween.tween_interval(FLASH_HOLD)
	flash_tween.tween_property(banner, "modulate:a", 0.0, FLASH_FADE)
	flash_tween.tween_callback(func(): banner.visible = false)


func _build_countdown() -> void:
	count_label = Style.label("", Style.display(), 360, Style.GOLD, 36)
	Style.drop_shadow(count_label, 12, 0.5)
	count_label.position = Vector2(960 - 400, 190)
	count_label.size = Vector2(800, 440)
	count_label.pivot_offset = Vector2(400, 220)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_label.visible = false
	add_child(count_label)
	lamps = Style.group(Vector2(960 - 170, 640), Vector2(340, 96))
	lamps.pivot_offset = lamps.size * 0.5
	lamps.visible = false
	lamps.draw.connect(_draw_lamps)
	add_child(lamps)


func _update_countdown() -> void:
	if game.state == game.State.COUNTDOWN and game.countdown > 0.0:
		var whole := ceili(game.countdown)
		if whole != count_seen:
			count_seen = whole
			count_label.text = str(whole)
			count_label.visible = true
			count_label.modulate.a = 1.0
			count_label.scale = Vector2(1.7, 1.7)
			count_label.rotation = deg_to_rad(-6.0 if whole % 2 == 0 else 6.0)
			var hit := count_label.create_tween().set_parallel()
			hit.tween_property(count_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			hit.tween_property(count_label, "rotation", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			hit.tween_property(count_label, "modulate:a", 0.0, 0.25).set_delay(0.72)
			if lamps_tween:
				lamps_tween.kill()
			lamps_lit = 4 - whole
			lamps_go = false
			lamps.visible = true
			lamps.modulate.a = 1.0
			lamps.queue_redraw()
	elif count_seen != 0:
		count_seen = 0
		count_label.visible = false
		if game.state == game.State.PLAY and lamps.visible:  # All green, then out of the way.
			lamps_go = true
			lamps.queue_redraw()
			lamps_tween = create_tween()
			lamps_tween.tween_interval(0.55)
			lamps_tween.tween_property(lamps, "modulate:a", 0.0, 0.3)
			lamps_tween.tween_callback(func(): lamps.visible = false)
		else:
			lamps.visible = false


func _draw_lamps() -> void:
	lamps.draw_style_box(Style.panel(48, Style.PANEL_SOLID), Rect2(Vector2.ZERO, lamps.size))
	for i in 3:
		var at := Vector2(70.0 + i * 100.0, lamps.size.y * 0.5)
		var on := lamps_go or i < lamps_lit
		var colour := Style.GREEN if lamps_go else (Style.GOLD if i == 2 else Style.RED)
		if on:
			lamps.draw_circle(at, 40.0, Color(colour, 0.22), true, -1.0, true)
		lamps.draw_circle(at, 31.0, colour if on else Color(colour, 0.14), true, -1.0, true)
		if on:
			lamps.draw_circle(at + Vector2(-9, -10), 8.0, Color(1.0, 1.0, 1.0, 0.45), true, -1.0, true)
