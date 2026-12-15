extends Control
## Read the choice even when the bend, bus roof or fog hides the actual props.
## Red always identifies the occupied lane. The two signs never swap sides.
const Style := preload("res://hud/hud_style.gd")
const Icon := preload("res://hud/hud_icon.gd")
const LABELS := {
	"clock": ["+5 SEK", "clock"], "double": ["2× PÅ STOPP", "star"],
	"pass": ["JULEKORT", "heart"], "express": ["EKSPRESS", "stop"],
	"coffee": ["TURBO", "bolt"], "ramp": ["HOPP +5 SEK", "up"],
	"sled": ["SPARK!", "warning"], "luggage": ["BAGASJE!", "warning"],
	"car": ["BIL!", "warning"], "snow": ["FONN!", "warning"],
	"nisse": ["NISSE!", "warning"], "cone": ["KJEGLE!", "warning"],
}
var game: Node
var styles := {}


func _draw() -> void:
	if game.state != game.State.PLAY:
		return
	# A moving car can enter the same lane as a pickup. Mark the car,
	# not the pickup, and only while the two vehicles are closing.
	for car in game.traffic:
		var distance: float = car.offset - game.offset_now
		var closing: float = game.bus.speed - game.TRAFFIC_SPEED * car.way
		if car.cool <= 0 and distance > 6 and distance < minf(105, closing * 2.2):
			_marker(car.node.position, game.bus.rams_cars())
	for item in game.course.ahead:
		if not item.active:
			continue
		var left: bool = item.lane < 0
		var label: Array = LABELS[item.kind]
		var tint: Color = People.AURA_COLOURS.get(item.kind, Style.BLUE if item.kind == "ramp" else Style.RED)
		if tint == Style.RED:
			var ram: bool = item.kind in ["car", "luggage", "sled"] and game.bus.boost_left * game.bus.speed > item.along - game.offset_now
			_marker(item.node.position, ram)
			if ram:
				tint = Style.GREEN
				label = ["MÅK VEI!", "bolt"]
		if not styles.has(tint):
			styles[tint] = Style.panel(18, Style.PANEL_SOLID, tint)
		var at := Vector2(475 if left else 1175, 284)
		var pin: Control = game.hud.view.play.pin
		if pin.visible and pin.get_global_rect().grow(12).intersects(Rect2(at, Vector2(270, 82))):
			at.y = 398
		var gap := ceili((item.along - game.offset_now) / 5) * 5
		var lane := "VENSTRE" if left else "HØYRE"
		draw_style_box(styles[tint], Rect2(at, Vector2(270, 82)))
		Icon.paint(self, label[1], Rect2(at + Vector2(15, 20), Vector2(42, 42)), tint)
		draw_string(Style.display(), at + Vector2(68, 37), label[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 31, tint)
		draw_string(Style.narrow(), at + Vector2(69, 68), "%s    %d m" % [lane, gap], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Style.SNOW)


func _marker(pos: Vector3, ram: bool) -> void:
	var at := pos + Vector3.UP * 4.4
	if game.camera.is_position_behind(at):
		return
	var point: Vector2 = game.camera.unproject_position(at)
	if not Rect2(56, 400, 1808, 360).has_point(point):
		return
	var tint := Style.GREEN if ram else Style.RED
	draw_circle(point, 20, Style.INK, true, -1, true)
	Icon.paint(self, "bolt" if ram else "warning", Rect2(point - Vector2(15, 15), Vector2(30, 30)), tint)
