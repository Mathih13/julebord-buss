extends Node
## Speech bubbles and their jokes. The texts are in jokes.json, so anyone can add lines without code.
## A joke is a text, or a list of texts that the passengers say in turn.
## Bubbles never change the game, so the order is shuffled and continues from team to team.

const FILE := "res://chatter/jokes.json"
const MAX_BUBBLES := 4
const READ_SECONDS := 1.1  # Time to notice a bubble, before the time per letter.
const LETTER_SECONDS := 0.042
const PAUSE := 4.0  # Quiet time between two conversations on the bus.
const STOP_ROOM := 170.0  # Small talk stops here, so the waiting passengers get the attention.
const GREET_AT := 110.0
const REPEAT := 25.0  # Seconds before the same situation gets a new comment.
const STILL_SECONDS := 3.0
const LOST_SECONDS := 0.7

var game: Node
var bus: Bus
var jokes := {}
var bubbles := []  # {label, target, height, left}
var waiting: Node3D  # Speaks at the stop after the first passenger.
var talk := []  # The rest of a conversation on the bus.
var decks := {}
var last := {}  # Last joke per kind, so a new deck never repeats it at once.
var rested := {}  # Seconds left before a situation can get a comment again.
var once := {}  # Comments that come one time per round.
var quiet := PAUSE
var still := 0.0
var lost := 0.0  # Seconds off the road.
var random := RandomNumberGenerator.new()


func setup(main: Node) -> void:
	game = main
	bus = main.bus
	jokes = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if game.autopilot:
		random.seed = 1  # Automatic runs give the same pictures each time.
	else:
		random.randomize()


func clear() -> void:
	for bubble in bubbles:
		bubble["label"].queue_free()
	bubbles.clear()
	talk.clear()
	waiting = null
	rested.clear()
	once.clear()
	quiet = PAUSE
	still = 0.0
	lost = 0.0


## An event: the line replaces what the speaker says now. A local joke about the stop comes first,
## then the general ones.
func say(kind: String, target: Node3D, place := "") -> void:
	if place.is_empty():
		place = game._next_stop()["name"]
	var local: Array = jokes["stops"].get(place, {}).get(kind, [])
	var key := kind + "@" + place
	if local.is_empty() or once.has(key):
		_start(_draw(kind, jokes[kind]), target)
		return
	once[key] = true
	_start(_draw(key, local), target)


## The first passenger at a stop knows the place. At a busy stop the last one speaks next.
## The bus goes quiet, because two bubbles near the stop are hard to read at speed.
func greet(stop: Dictionary) -> void:
	var people: Array = stop["people"]
	if people.is_empty():
		return
	for bubble in bubbles.duplicate():
		_drop(bubble)
	talk.clear()
	say("waiting", people[0]["node"], stop["name"])
	waiting = people[-1]["node"] if people.size() > 4 else null


## A comment that waits its turn. It never interrupts, and the same situation needs a rest.
func remark(kind: String) -> void:
	if rested.get(kind, 0.0) > 0.0 or not bubbles.is_empty():
		return
	rested[kind] = REPEAT
	say(kind, bus)


func tick(dt: float, playing: bool) -> void:
	for kind in rested:
		rested[kind] -= dt
	_age(dt)
	if playing:
		_small_talk(dt)


func _small_talk(dt: float) -> void:
	still = still + dt if absf(bus.speed) < 1.0 and not game.course.boarding() else 0.0
	lost = lost + dt if not bus.on_road and not bus.airborne and absf(bus.speed) > 4.0 else 0.0
	if game.rules.time_left <= 30.0 and not once.has("hurry"):
		once["hurry"] = true
		say("hurry", bus)
	if not bubbles.is_empty():
		quiet = PAUSE
		return
	if waiting:
		if waiting.visible and bus.global_position.distance_to(waiting.global_position) < GREET_AT:
			say("waiting", waiting)
		waiting = null
		return
	if not talk.is_empty():
		_show(talk.pop_front(), bus)
		return
	if still > STILL_SECONDS:
		remark("idle")
	elif bus.speed < -2.0:
		remark("reverse")
	elif lost > LOST_SECONDS:
		remark("offroad")
	elif game._in_tunnel():
		remark("tunnel")
	for place in jokes["places"]:
		if once.has(place["from"]) or game.offset_now > place["to"]:
			continue
		if game.offset_now > place["from"] - STOP_ROOM:  # No small talk just before the place.
			quiet = maxf(quiet, 0.5)
		if game.offset_now > place["from"]:
			once[place["from"]] = true
			_start(_draw("place%d" % place["from"], place["lines"]), bus)
			return
	quiet -= dt
	var gap: float = game._next_stop()["along"] - game.offset_now
	if quiet <= 0.0 and gap > STOP_ROOM:
		say("chat", bus)


## Deals the jokes of a kind like cards: all of them come before one comes again.
func _draw(kind: String, lines: Array) -> Variant:
	if decks.get(kind, []).is_empty():
		var deck := lines.duplicate()
		for i in range(deck.size() - 1, 0, -1):
			var j := random.randi_range(0, i)
			var other = deck[i]
			deck[i] = deck[j]
			deck[j] = other
		if deck.size() > 1 and str(deck[-1]) == str(last.get(kind)):
			deck.push_front(deck.pop_back())
		decks[kind] = deck
	last[kind] = decks[kind].pop_back()
	return last[kind]


func _start(joke: Variant, target: Node3D) -> void:
	if target == bus:
		talk.clear()
		if joke is Array:
			talk = joke.slice(1)
	_show(joke[0] if joke is Array else joke, target)


func _show(text: String, target: Node3D) -> void:
	for bubble in bubbles.duplicate():  # One speaker, one bubble.
		if bubble["target"] == target:
			_drop(bubble)
	if bubbles.size() >= MAX_BUBBLES:
		_drop(bubbles[0])
	bubbles.append({"label": game.hud["view"].say(text), "target": target,
		"left": READ_SECONDS + LETTER_SECONDS * text.length(), "height": 5.5 if target == bus else 3.2})


func _drop(bubble: Dictionary) -> void:
	bubbles.erase(bubble)
	bubble["label"].queue_free()


func _age(dt: float) -> void:
	for bubble in bubbles.duplicate():
		bubble["left"] -= dt
		var label: Control = bubble["label"]
		var target: Node3D = bubble["target"]
		if bubble["left"] <= 0.0 or not target.visible:
			_drop(bubble)
			continue
		var at: Vector3 = target.global_position + Vector3.UP * bubble["height"]
		var camera: Camera3D = game.camera
		label.visible = not camera.is_position_behind(at)
		var play: Control = game.hud["view"].play
		var pin: Control = play.pin
		var avoid := pin.get_global_rect() if pin.visible and pin.modulate.a > 0.25 else Rect2()
		var screen := camera.unproject_position(at)
		if play.banner.visible:
			screen.y = maxf(365, screen.y)
		label.place(screen, avoid)
