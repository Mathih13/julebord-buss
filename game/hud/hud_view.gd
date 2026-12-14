extends Control
## HUD module: the root of everything drawn in 2D on top of the 3D world. It builds the displays,
## fills the `hud` dictionary that main.gd reads and writes, and shows the right screen for the
## state of the game. main.gd calls `setup`, `sync`, `flash` and `say`. The rest is read from the game.
##
##   hud_style.gd    colours, fonts, panel shapes: tune the look there
##   hud_play.gd     score, clock, next stop, badges, speedometer, events, countdown
##   hud_menu.gd     title screen       hud_select.gd   vehicle card
##   hud_results.gd  results screen     hud_bubble.gd   speech bubbles
##   hud_led.gd      dot matrix display hud_digits.gd   numbers that do not jump
##   hud_icon.gd     icons              ../minimap.gd   the map

const Style := preload("res://hud/hud_style.gd")
const Play := preload("res://hud/hud_play.gd")
const Menu := preload("res://hud/hud_menu.gd")
const Select := preload("res://hud/hud_select.gd")
const Results := preload("res://hud/hud_results.gd")
const Bubble := preload("res://hud/hud_bubble.gd")

const SHOW := true  # false hides the whole 2D layer, to measure what it costs.
const DIM_MIDDLE := 0.3  # How dark the menus make the middle of the fly-over.
const DIM_RIM := 0.84  # And the edges, where the text is.
const BUBBLE_GAP := 8.0  # Room between two speech bubbles.

var game: Node
var hud: Dictionary
var play: Control
var menu: Control
var select: Control
var results: Control
var speech: Control
var shown_state := -1
var bubbles_made := 0


func setup(main: Node) -> void:
	game = main
	hud = main.hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud["layer"].visible = SHOW

	play = Play.new()
	add_child(play)
	play.setup(main)
	speech = Style.group()
	add_child(speech)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ShaderMaterial.new()
	shade.shader = load("res://hud/hud_vignette.gdshader")
	shade.set_shader_parameter("middle", DIM_MIDDLE)
	shade.set_shader_parameter("rim", DIM_RIM)
	dim.material = shade
	add_child(dim)
	hud["dim"] = dim

	menu = Menu.new()
	add_child(menu)
	menu.setup(main)
	results = Results.new()
	add_child(results)
	results.setup(main)
	select = Select.new()
	add_child(select)
	select.setup(main)

	for key in ["title", "subtitle", "center"]:
		# main.gd writes the texts of the menu here. The screens above show them in their own way.
		var plain := Style.label("", Style.text(), 32)
		plain.visible = false
		add_child(plain)
		hud[key] = plain
	var credits := Style.label("", Style.text(), 22, Style.SNOW, 6)
	credits.position = Vector2(0, 1030)
	credits.size = Vector2(1920, 0)
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(credits)
	hud["credits"] = credits
	sync()


## Shows the screen that fits the state of the game. Safe to call at any time.
func sync() -> void:
	var state: int = game.state
	if state == shown_state:
		return
	var before := shown_state
	shown_state = state
	var states: Dictionary = game.State
	play.visible = state == states.COUNTDOWN or state == states.PLAY
	menu.visible = state == states.NAME
	results.visible = state == states.RESULTS
	if state == states.NAME:
		menu.open()
		if hud["name"].visible:
			hud["name"].grab_focus()
	elif state == states.SELECT:
		select.open()
	elif state == states.RESULTS:
		results.open()
	elif state == states.COUNTDOWN or before != states.COUNTDOWN:
		play.begin_round()


func _process(dt: float) -> void:
	sync()
	if not SHOW:
		return
	if play.visible:
		play.update(dt)
		_part_bubbles()
	elif menu.visible:
		menu.refresh(hud["title"].text, hud["subtitle"].text)


## Speakers that stand close together: the later bubble moves up, and its tail grows.
func _part_bubbles() -> void:
	var taken := []
	for bubble in speech.get_children():
		if bubble.is_queued_for_deletion():
			continue
		var box: Rect2 = bubble.home
		for turn in 2:  # A move can put it on top of another one.
			for other in taken:
				if box.grow(BUBBLE_GAP).intersects(other):
					box.position.y = other.position.y - box.size.y - BUBBLE_GAP
		bubble.lift = bubble.home.position.y - box.position.y
		taken.append(box)


## The event line: "Krasj!  -50".
func flash(text: String, colour: Color) -> void:
	play.flash(text, colour)


## A new speech bubble. main.gd puts it over the speaker each frame with `place`.
func say(text: String) -> Control:
	var bubble := Bubble.new()
	speech.add_child(bubble)
	bubble.setup(text, bubbles_made)
	bubbles_made += 1
	return bubble
