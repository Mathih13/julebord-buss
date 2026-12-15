class_name Rules
extends RefCounted
## Score, clock and high score rules. No nodes here, so tests/test_rules.gd can run them headless.

const ROUND_SECONDS := 300.0
const PRECISE_STOP := 60
const POINTS_PER_PASSENGER := 10
const MAX_STREAK := 5
const CRASH_PENALTY := 50
const NISSE_PENALTY := 100
const SLED_PENALTY := 20
const CONE_PENALTY := 10
const CRASH_COOLDOWN := 1.0  # One scrape along a wall counts as one crash.
const CLOCK_BONUS := 5.0
const PASS_SECONDS := 24.0
const EXPRESS_SECONDS := 10.0
const EXPRESS_SPEED := 16.0
const EXPRESS_HOLD := 0.25
const STUNT_LIMIT := 120
const DOUBLE_SECONDS := 10.0
const MAX_HIGH_SCORES := 10
const FINISH_POINTS_PER_SECOND := 20
const TURBO_AFTER := [0.5, 1.0, 1.7]  # Seconds of drift for each turbo level.
const TURBO_POINTS := [0, 5, 10, 20]  # The best drift (x3, lined up) pays 120. A drift should never beat a good stop.
const TURBO_BOOST := [0.0, 0.7, 1.2, 1.8]  # Seconds of boost for each turbo level.
const MAX_TURBO_CHAIN := 3
const TURBO_POINT_GAP := 6.0  # Seconds between paid turbos, so weaving down a straight earns nothing. The boost always works.
const AIR_POINTS_PER_SECOND := 75

var score := 0
var streak := 0
var passengers := 0
var crashes := 0
var time_left := ROUND_SECONDS
var pass_left := 0.0
var express_left := 0.0
var double_left := 0.0
var crash_cooldown := 0.0
var turbo_chain := 0  # Turbos in a row without a crash.
var turbo_wait := 0.0
var passenger_value := 1.0  # Vehicles with more seats earn more per passenger.


func tick(dt: float) -> void:
	time_left = maxf(time_left - dt, 0.0)
	pass_left = maxf(pass_left - dt, 0.0)
	express_left = maxf(express_left - dt, 0.0)
	double_left = maxf(double_left - dt, 0.0)
	crash_cooldown = maxf(crash_cooldown - dt, 0.0)
	turbo_wait = maxf(turbo_wait - dt, 0.0)


func is_over() -> bool:
	return time_left <= 0.0


## A clean stop grows the streak, and the streak multiplies the points.
func serve_stop(count: int, precise := false) -> int:
	streak = mini(streak + 1, MAX_STREAK)
	passengers += count
	# Seat capacity sets the fare. The reliability bonus belongs to the driver.
	var fare := int(count * POINTS_PER_PASSENGER * passenger_value)
	if precise:
		fare += PRECISE_STOP
	var gained := (fare + count * POINTS_PER_PASSENGER * (streak - 1)) * (2 if double_left > 0.0 else 1)
	express_left = 0.0
	score += gained
	return gained


## Returns the points lost, or 0 while the cooldown runs.
func crash(penalty := CRASH_PENALTY) -> int:
	if crash_cooldown > 0.0:
		return 0
	crash_cooldown = CRASH_COOLDOWN
	crashes += 1
	if pass_left > 0.0:
		pass_left = 0.0
		return 0
	streak = 0
	turbo_chain = 0
	return _lose(penalty)


func sled() -> int:
	return _lose(SLED_PENALTY)


func cone() -> int:
	return _lose(CONE_PENALTY)


## Turbo level for a drift of this length: 0 to 3.
static func turbo_level(seconds: float) -> int:
	var level := 0
	for after in TURBO_AFTER:
		if seconds >= after:
			level += 1
	return level


## Pays for a finished drift. `lined_up` means the driver let go facing down the road, which doubles it.
func turbo(seconds: float, lined_up: bool) -> Dictionary:
	var level := turbo_level(seconds)
	if level == 0:
		return {"level": 0, "points": 0, "boost": 0.0}
	if turbo_wait > 0.0:
		return {"level": level, "points": 0, "boost": TURBO_BOOST[level]}
	turbo_wait = TURBO_POINT_GAP
	turbo_chain = mini(turbo_chain + 1, MAX_TURBO_CHAIN)
	var points: int = TURBO_POINTS[level] * turbo_chain
	points *= 2 if lined_up else 1
	score += points
	return {"level": level, "points": points, "boost": TURBO_BOOST[level]}


func air(seconds: float) -> int:
	var points := mini(STUNT_LIMIT, int(seconds * AIR_POINTS_PER_SECOND))
	score += points
	return points


## Reaching the end of the line turns the seconds left into points.
func finish() -> int:
	var bonus := mini(STUNT_LIMIT, ceili(time_left) * FINISH_POINTS_PER_SECOND)
	score += bonus
	time_left = 0.0
	return bonus


func _lose(points: int) -> int:
	var lost := mini(points, score)
	score -= lost
	return lost


## Keeps the best score of each team, highest first.
static func add_high_score(list: Array, team: String, points: int, vehicle := "") -> Array:
	var result := list.duplicate(true)
	var found := false
	for entry in result:
		if entry["team"] == team:
			found = true
			if points > int(entry["score"]):
				entry["score"] = points
				entry["vehicle"] = vehicle
	if not found:
		result.append({"team": team, "score": points, "vehicle": vehicle})
	result.sort_custom(func(a, b): return a["score"] > b["score"])
	return result.slice(0, MAX_HIGH_SCORES)
