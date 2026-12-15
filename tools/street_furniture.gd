extends RefCounted
## M1 roadside observations, distances in metres along the Entur centreline.
## Signed setback in driving direction (+ right). Keep room for gameplay, even
## where the photographed verge is only a metre from the bus. Render only.
const STEEL := Color("778699")
const SILVER := Color("c3ced6")
const SNOW := Color("eff8ff")
const SOIL := Color("594639")
const DARK := Color("253142")
const LENS := Color("86ffe8")
const AMBER := Color("ffd461")
const RUNS := [
	# from, to, setback, height, construction
	[311,390,-8.6,0.84,"rail"], [365,432,9,2.2,"stone"],
	[443,582,-8,0.9,"rail"], [505,607,9,0.85,"rail"],
	[612,754,-9,2.4,"stone"], [823,856,10,3.6,"stone"],
	[1626,1666,-11,4,"stone"], [1655,1715,9,0.85,"rail"],
	[1816,1932,15,2.3,"screen"], [1922,2000,-9,0.9,"rail"],
	[2070,2164,10,3.1,"stone"], [2258,2455,-8.5,0.9,"rail"],
	[2290,2630,9,1.35,"concrete"], [2480,2980,-14,11,"rock"],
	[2480,2900,-8,0.84,"rail"], [2600,2800,11,1.8,"fence"],
	[2950,3320,-12,13,"rock"], [2930,3315,-8,0.88,"rail"],
	[3045,3190,11,1.65,"fence"], [3300,3370,9,1.25,"concrete"],
	[3445,3542,-10,3.4,"stone"], [3490,3550,11,1.7,"fence"],
	[3620,3710,10,0.94,"rail"], [3750,3970,11,1.9,"fence"],
	[4595,4622,-9,0.72,"hedge"], [4705,4763,-8,1.05,"fence"],
	[5430,5575,7.1,1.06,"fence"], [5590,5655,-8.2,0.92,"rail"],
	[5695,5744,8.5,1.65,"white"], [5760,5787,8.2,0.7,"hedge"],
	[5886,5927,-8.6,0.8,"hedge"], [5984,6032,-8.7,1.6,"red"],
	[6062,6113,9.8,1.8,"red"], [6080,6204,-9.8,0.87,"hedge"],
	[6226,6330,-9,1.7,"hedge"], [6346,6450,8,0.94,"white"],
	[6487,6572,8.8,2,"screen"], [6688,6820,11,1.1,"hedge"],
	[6865,7044,11,1.6,"hedge"], [7112,7164,-10,1.4,"stone"],
	[7254,7305,7.6,1.14,"rail"], [7312,7352,-11,6.3,"rock"],
	[7325,7354,11,6.8,"rock"], [7834,7880,-11,5.5,"rock"],
	[8118,8315,9,0.94,"rail"], [8472,8570,-8.2,0.9,"rail"],
	[8612,9235,-8.5,0.84,"rail"], [8860,9205,-13,2.9,"screen"],
	[9030,9142,9,3.0,"screen"], [9142,9222,11,5.2,"rock"],
	[9360,9438,10,0.82,"rail"], [9520,9778,11,8.4,"rock"],
	[9520,9883,8,0.85,"rail"], [9490,9780,-13,2.35,"screen"],
	[9995,10350,8.2,0.9,"rail"], [10060,10323,-14,4.3,"stone"],
	[10390,10506,10,2.2,"stone"], [11622,12044,12,12.8,"rock"],
	[11622,12064,8.6,0.84,"rail"], [12064,12205,9.1,0.88,"rail"],
	[12190,12252,-8.7,1.0,"rail"], [12304,12340,9,1.0,"hedge"],
	[12336,12390,9,1.0,"concrete"], [12340,12393,-8.6,1.0,"rail"],
]
const GANTRIES := [
	[527,"Sentrum","Vågsbygd"], [2505,"Sentrum","E18"], [2753,"E18","Sentrum"],
	[3120,"Sentrum","Havn"], [5790,"Lund","UiA"], [8690,"E18","Vige"],
	[9006,"Vige","Oslo"], [9812,"E18","Søm"], [10696,"Oslo","Søm"]
]
const SIGNALS := [4582,4660,4809,4877,5148,5350,5809,5876,5940,6234,6640]
var bake: SceneTree
var points := PackedVector3Array()

func build(builder: SceneTree, route: Dictionary) -> void:
	bake = builder
	for i in route.path.size():
		points.append(Vector3(route.path[i][0], route.heights[i]+0.1, route.path[i][1]))
	for row in RUNS:
		_run(row[0],row[1],row[2],row[3],row[4])
	for row in GANTRIES:
		_gantry(row[0],row[1],row[2])
	for s in SIGNALS:
		_signal(s)
	for s in [278,431,3418,3570,7244,7928,8308,12270]:
		_yield_sign(s)


func _point(m: float) -> Vector3:
	var i := clampi(floori(m/10.0),0,points.size()-2)
	return points[i].lerp(points[i+1], clampf(m/10.0-i,0.0,1.0))


func _frame(m: float, x: float) -> Transform3D:
	var forward := _point(m+4)-_point(m-4)
	forward.y = 0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	return Transform3D(Basis(right,Vector3.UP,-forward),_point(m)+right*x)


func _run(start: int, end: int, x: float, height: float, style: String) -> void:
	var step := 4 if style in ["rail","stone","fence"] else 5
	var count := ceili(float(end-start)/step)
	var last := _frame(start,x)
	for i in range(1,count+1):
		var next := _frame(lerpf(start,end,float(i)/count),x)
		var delta := next.origin-last.origin
		var length := delta.length()
		if length < 0.5 or length > 9:
			last = next
			continue
		var axes := Basis.looking_at(delta, Vector3.UP)
		bake._at(last.origin.lerp(next.origin,0.5), axes, 370)
		last = next
		var z := length*0.5
		if style in ["rail","fence"]:
			bake._box(Vector3(0,height*0.38,z),Vector3(0.11,height+0.65,0.12),STEEL)
			bake._box(Vector3(0,height-0.1,0),Vector3(0.17,0.23,length+0.08),SILVER)
			bake._box(Vector3(0,height+0.04,0),Vector3(0.19,0.06,length+0.08),SNOW)
			if style == "fence":
				for j in 8:
					bake._box(Vector3(0,height*0.4,z-(j+0.5)*length/8),Vector3(0.055,height,0.06),STEEL)
			elif i%3 == 0:
				bake._box(Vector3(0,height,z),Vector3(0.23,0.12,0.1),AMBER,0.42)
		elif style == "rock":
			_cliff(i, count, height, length, signf(x))
		elif style == "stone":
			var rows := ceili(height/0.62)
			var h := height/rows
			for j in range(-1,rows):
				for k in 2:
					var shift := (k-0.5)*z
					var colour := STEEL.lerp(SOIL,0.28+0.2*sin(i*31+j*3+k))
					bake._box(Vector3(0,h*(j+0.5),shift),Vector3(0.78+0.13*cos(i*17+j+k),h-0.025,z-0.025),colour)
			bake._box(Vector3(0,height,0),Vector3(0.92,0.12,length+0.08),SNOW)
		else:
			var tint: Color = {"red":Color("963826"),"white":SNOW,"hedge":Color("22463d"),
				"screen":SOIL,"concrete":STEEL}[style]
			var width := 1.1 if style=="hedge" else 0.34
			bake._box(Vector3(0,height*0.5-0.35,0),Vector3(width,height+0.7,length+0.12),tint)
			bake._box(Vector3(0,height,0),Vector3(width+0.09,0.12,length+0.1),SNOW)
			if style in ["red","white","screen"]:
				for k in 3:
					bake._box(Vector3(0,height*0.5-0.2,z-k*length/3),Vector3(0.45,height+0.45,0.13),tint.lightened(0.14))


func _cliff(i: int, count: int, height: float, length: float, side: float) -> void:
	var h := height*clampf(minf(i,count-i+1)/4,0.38,1.0)
	for j in 3:
		var rise := h*(0.25+j*0.31)+0.54*sin(i*2+j)
		var size := Vector3(4.4,h*0.57+1.7,length+1.45)
		var pos := Vector3(side*(2.5+j*0.66+sin(3*i+j)),rise-1,0)
		var angle := side*(-0.16+0.12*sin(j+i))
		bake._box(pos,size,STEEL.lerp(SOIL,0.53+0.19*cos(i+7*j)),0,angle)
		if j==2:
			bake._box(pos+Basis(Vector3.BACK,angle)*Vector3.UP*size.y*0.5,Vector3(4.5,0.23,size.z),SNOW,0,angle)


func _gantry(m: float, left: String, right: String) -> void:
	var t := _frame(m,0)
	bake._at(t.origin,t.basis,550)
	for side in [-1,1]:
		bake._box(Vector3(side*8.9,3.8,0),Vector3(0.28,10.4,0.32),STEEL)
		var x: float = side*3.32
		bake._box(Vector3(x,8.34,0.21),Vector3(6.43,1.94,0.16),DARK)
		bake._box(Vector3(x,8.34,0.31),Vector3(6.28,1.79,0.07),AMBER,0.28)
		_text(Vector3(x,8.56,0.366),left if side<0 else right,0.009)
		for j in [-1,1]:
			bake._bar(Vector3(x,8.06,0.37),Vector3(x+j*0.22,7.79,0.37),0.1,0.08,DARK)
		bake._box(Vector3(x,7.85,0.37),Vector3(0.09,0.41,0.09),DARK)
	for y in [8.0,8.87]:
		bake._box(Vector3(0,y,0),Vector3(18,0.18,0.24),SILVER)
	for j in 18:
		bake._bar(Vector3(j-9,8.0,0),Vector3(j-8,8.87,0),0.09,0.09,STEEL)


func _text(pos: Vector3, words: String, scale: float) -> void:
	var text := TextMesh.new()
	text.font = preload("res://assets/third_party/google-fonts/barlow-condensed/BarlowCondensed-Bold.ttf")
	text.font_size = 80
	text.pixel_size = scale
	text.text = words
	text.depth = 0
	bake.tool.set_color(DARK)
	bake.tool.set_uv(Vector2.ZERO)
	bake.tool.set_normal(bake.frame.basis.z)
	for p in text.get_faces():
		bake.tool.add_vertex(bake.frame*(pos+p))


func _signal(m: float) -> void:
	var t := _frame(m,7.36)
	bake._at(t.origin,t.basis,260)
	bake._box(Vector3(0,1.75,0),Vector3(0.14,4.8,0.14),STEEL)
	bake._box(Vector3(0,3.2,0.12),Vector3(0.53,1.48,0.34),DARK)
	for i in 3:
		var y := 2.76+i*0.44
		bake._box(Vector3(0,y,0.3),Vector3(0.29,0.29,0.08),LENS if i==0 else STEEL,1.1 if i==0 else 0.0)
		bake._box(Vector3(0,y+0.17,0.39),Vector3(0.41,0.055,0.31),DARK)


func _yield_sign(m: float) -> void:
	var t := _frame(m,8.7)
	bake._at(t.origin,t.basis,250)
	bake._box(Vector3(0,1.4,0),Vector3(0.12,3.8,0.12),STEEL)
	for j in 2:
		var r := 0.71 if j==0 else 0.48
		bake.tool.set_color(Color("ce2830") if j==0 else SNOW)
		bake.tool.set_uv(Vector2(0.17,0))
		bake.tool.set_normal(t.basis.z)
		for p in [Vector2(-1,0.57),Vector2(1,0.57),Vector2(0,-1.15)]:
			bake.tool.add_vertex(t*Vector3(p.x*r,2.93+p.y*r,0.12+j*0.02))
