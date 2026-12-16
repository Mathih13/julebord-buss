extends Control
## HUD module: the vehicle select screen. A card on the right with the name, one line about the
## vehicle and its five stats, while the camera sweeps round the vehicle on the left.

const Style := preload("res://hud/hud_style.gd")
const Icon := preload("res://hud/hud_icon.gd")
const StatBar := preload("res://hud/hud_statbar.gd")

const CARD_AT := Vector2(1170, 150)
const CARD_SIZE := Vector2(680, 772)
const STATS := ["Fart", "Akselerasjon", "Styring", "Passasjerer", "Tyngde"]
const ROW := 78.0

var game: Node
var hud: Dictionary
var team_chip: Panel
var team_label: Label
var card: Panel
var arrows := []  # Left and right.
var dots: Control
var picked := -1
var keys: HBoxContainer


func setup(main: Node) -> void:
	game = main
	hud = main.hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	hud["select"] = self

	# Who is choosing: the room must see whose turn it is.
	team_chip = Style.box(Vector2(36, 28), Vector2(300, 68), Style.panel(22))
	add_child(team_chip)
	var badge := Style.line_badge(36.0)
	badge.position = Vector2(18, 16)
	team_chip.add_child(badge)
	team_label = Style.label("", Style.bold(), 32)
	team_label.position = Vector2(badge.position.x + badge.size.x + 14.0, 13)
	team_chip.add_child(team_label)

	card = Style.box(CARD_AT, CARD_SIZE, Style.panel(30))
	add_child(card)
	for i in 2:
		var arrow := Style.box(Vector2(26.0 if i == 0 else CARD_SIZE.x - 26.0 - 72.0, 30), Vector2(72, 72), Style.flat(Style.GOLD, 36))
		arrow.pivot_offset = Vector2(36, 36)
		var head := Icon.make("left" if i == 0 else "right", 34, Style.INK)
		head.position = Vector2(17.0 if i == 0 else 21.0, 19)
		arrow.add_child(head)
		card.add_child(arrow)
		arrows.append(arrow)
	var title := Style.label("", Style.display(), 60, Style.GOLD)
	title.position = Vector2(110, 26)
	title.size = Vector2(CARD_SIZE.x - 220.0, 80)
	title.pivot_offset = title.size * 0.5
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(title)
	hud["select_name"] = title
	dots = Style.group(Vector2(0, 116), Vector2(CARD_SIZE.x, 16))
	dots.draw.connect(_draw_dots)
	card.add_child(dots)
	var about := Style.label("", Style.text(), 31)
	about.position = Vector2(44, 146)
	about.size = Vector2(CARD_SIZE.x - 88.0, 84)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	about.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(about)
	hud["select_about"] = about
	var rule := ColorRect.new()
	rule.color = Style.TRACK
	rule.position = Vector2(44, 248)
	rule.size = Vector2(CARD_SIZE.x - 88.0, 2)
	card.add_child(rule)

	var bars := []
	for i in STATS.size():
		var stat := Style.label(STATS[i], Style.bold(), 31)
		stat.position = Vector2(44, 276 + i * ROW)
		card.add_child(stat)
		var bar := StatBar.new()
		bar.position = Vector2(292, 280 + i * ROW)
		bar.size = Vector2(CARD_SIZE.x - 292.0 - 44.0, 32)
		bar.custom_minimum_size = bar.size
		bar.max_value = 5
		card.add_child(bar)
		bars.append(bar)
	hud["select_bars"] = bars

	# "Piltaster: velg     Enter: kjør     Esc: tilbake", with the keys as pictures.
	keys = Style.row(10)
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	keys.position = Vector2(20, CARD_SIZE.y - 86.0)
	keys.size = Vector2(CARD_SIZE.x - 20.0, 50)
	card.add_child(keys)
	_show_keys()
	main.pad.changed.connect(_show_keys)


func _show_keys() -> void:
	for child in keys.get_children():
		child.queue_free()
	var pad: Node = game.pad
	for key in ["left", "right"]:
		keys.add_child(Style.keycap("", 48.0, key))
	keys.add_child(Style.label("velg", Style.text(), 28))
	for pair in [["a", "Enter", "kjør"], ["b", "Esc", "tilbake"]]:
		keys.add_child(Style.spacer(16))
		keys.add_child(pad.cap(pair[0], 48.0) if pad.active else Style.keycap(pair[1], 48.0))
		keys.add_child(Style.label(pair[2], Style.text(), 28))


## Called when the select screen comes up.
func open() -> void:
	team_label.text = game.team
	team_chip.size.x = team_label.position.x + team_label.get_minimum_size().x + 26.0
	picked = game.selected_vehicle
	dots.queue_redraw()
	card.position.x = CARD_AT.x + 80.0
	card.modulate.a = 0.0
	var slide := create_tween().set_parallel()
	slide.tween_property(card, "position:x", CARD_AT.x, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	slide.tween_property(card, "modulate:a", 1.0, 0.2)


func _process(_dt: float) -> void:
	if not visible or game.selected_vehicle == picked:
		return
	# A new vehicle: the arrow on that side gives a push, and the name pops.
	var count := Bus.VEHICLES.size()
	var forward: bool = posmod(game.selected_vehicle - picked, count) == 1
	picked = game.selected_vehicle
	dots.queue_redraw()
	var arrow: Panel = arrows[1 if forward else 0]
	arrow.scale = Vector2(1.3, 1.3)
	var title: Label = hud["select_name"]
	title.scale = Vector2(1.15, 1.15)
	var push := create_tween().set_parallel()
	push.tween_property(arrow, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	push.tween_property(title, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## One dot per vehicle, the chosen one lit.
func _draw_dots() -> void:
	var count := Bus.VEHICLES.size()
	var left := CARD_SIZE.x * 0.5 - (count - 1) * 13.0
	for i in count:
		var on := i == picked
		dots.draw_circle(Vector2(left + i * 26.0, 8), 7.0 if on else 5.0, Style.GOLD if on else Style.TRACK, true, -1.0, true)
