extends RefCounted

## Street ornament in metres. All details are high on facades or behind the
## boundary. They share one opaque, vertex-coloured mesh; no new physics.
const Props = preload("res://art/dust2/dust2_props.gd")
const IVORY := Color("#dbc7a1")
const BRASS := Color("#be8a4c")
const SHADE := Color("#493331")
const INK := Color("#1a3e49")
const JADE := Color("#276d72")
const CLAY := Color("#a14b37")
const UP := Vector3.UP
var mesh := Props.MeshBuf.new(true)


func _panel(c: Vector3, x: Vector3, y: Vector3, col: Color) -> void:
	mesh.push_quad(c - x - y, c + x - y, c + x + y, c - x + y, x.cross(y), col)


func _diamond(c: Vector3, x: Vector3, y: Vector3, col: Color) -> void:
	mesh.push_quad(c - x, c + y, c + x, c - y, x.cross(y), col)


## Alternating glazed voussoirs above, never within, the playable opening.
func portal(c: Vector3, right: Vector3, width: float, rise: float, glaze: Color) -> void:
	var n := right.cross(UP)
	var center := c + UP * 0.055
	var x := right * (width * 0.5)
	var y := UP * rise
	var rim := center + n * 0.085
	const COUNT := 19
	for i in COUNT:
		var a := PI * i / COUNT
		var b := PI * (i + 1) / COUNT
		var p := x * cos(a) + y * sin(a)
		var q := x * cos(b) + y * sin(b)
		var shade := INK.lerp(glaze, 0.37 + 0.044 * (i % 3)).darkened(0.27)
		mesh.push_tri(center, center + p, center + q, n, shade)
		mesh.push_quad(center + p * 0.83, center + q * 0.83, rim + q * 0.83, rim + p * 0.83, -p, SHADE)
		var col := IVORY.darkened(0.10) if i % 2 == 0 else glaze
		if i == COUNT / 2:
			col = BRASS
		mesh.push_quad(rim + p * 0.83, rim + q * 0.83, rim + q, rim + p, n, col)
		mesh.push_quad(center + p, center + q, rim + q, rim + p, p, IVORY.darkened(0.28))
		var pt := center + (p + q) * 0.323 + n * 0.012
		_diamond(pt, (q - p) * 0.20, (q + p) * 0.046, BRASS if i % 2 == 0 else IVORY)
	# Fanlight hub and the thin contrasting sill.
	var hub := center + n * 0.026 + y * 0.29
	_diamond(hub, right * rise * 0.23, y * 0.225, IVORY)
	_panel(hub + n * 0.015, right * rise * 0.16, y * 0.155, IVORY)
	_diamond(hub + n * 0.025, right * rise * 0.122, y * 0.12, glaze)
	_panel(rim + n * 0.015 + UP * 0.033, x * 1.025, UP * 0.06, BRASS)


## Narrow ceramic frieze. Kept above the sightline and below the roof coping.
func mosaic(c: Vector3, right: Vector3, width: float, glaze: Color) -> void:
	var n := right.cross(UP)
	var a := right * width * 0.5
	var mid := c + n * 0.04
	_panel(mid, a, UP * 0.155, INK)
	for v: float in [-0.137, 0.137]:
		_panel(mid + n * 0.012 + UP * v, a, UP * 0.017, BRASS)
	var count := int(width / 0.35)
	for i in count:
		var p := mid + a * ((i + 0.5) * 2.0 / count - 1.0) + n * 0.018
		_diamond(p, right * 0.157, UP * 0.107, glaze if i % 2 else IVORY)
		if i % 2 == 0:
			_diamond(p + n * 0.015, right * 0.076, UP * 0.059, glaze)


## Dyers' rugs hung from selected upper shutters. Make the two neighbourhoods
## recognisable from a distance without colouring the fight at street level.
func rug(c: Vector3, right: Vector3, dye: Color, length: float) -> void:
	var n := right.cross(UP)
	var x := right * 0.46
	var center := c - UP * (length * 0.5)
	var half := UP * (length * 0.5)
	_panel(center - n * 0.03 - UP * 0.043, x * 1.05, half, SHADE)
	_panel(center, x, half, dye)
	for v: float in [-1.0, 1.0]:
		_panel(center + n * 0.008 + x * 0.86 * v, x * 0.046, half, BRASS)
		_panel(center + n * 0.008 + half * 0.78 * v, x, UP * 0.036, IVORY)
		_panel(center + n * 0.012 + half * 0.87 * v, x, UP * 0.018, INK)
	_diamond(center + n * 0.012, x * 0.72, half * 0.64, IVORY)
	_diamond(center + n * 0.018, x * 0.59, half * 0.52, INK)
	_diamond(center + n * 0.026, x * 0.27, half * 0.235, BRASS)
	for i in 11:
		var p := c - half * 2.0 + x * (i - 5) * 0.18 - UP * 0.035
		_panel(p, right * 0.016, UP * 0.046, IVORY)


## Bougainvillea tumbling from a sill or parapet. Clusters use opaque facets
## instead of alpha-cut cards, so they stay legible as the camera moves.
func flowers(c: Vector3, right: Vector3, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n := right.cross(UP)
	for k in 7:
		var p := c + right * (k - 3) * 0.183 + n * rng.randf_range(0.01, 0.10) + UP * 0.19
		var count := rng.randi_range(3, 7)
		for j in count:
			p += right * rng.randf_range(-0.11, 0.11) - UP * 0.129
			var w := rng.randf_range(0.119, 0.198) * (1.0 - 0.085 * j)
			var leaf := Color("#284a39").lerp(Color("#779043"), rng.randf())
			var peak := p + n * w
			var tip := p - UP * (w * 1.55)
			var l := p - right * w
			var r := p + right * w
			mesh.push_tri(l, p + UP * w, peak, n, leaf)
			mesh.push_tri(p + UP * w, r, peak, n, leaf.lightened(0.055))
			mesh.push_tri(l, peak, tip, n, leaf.darkened(0.2))
			mesh.push_tri(r, peak, tip, n, leaf.darkened(0.075))
			if rng.randf() < 0.74:
				var petal := Color("#921940").lerp(Color("#d05877"), rng.randf())
				_diamond(peak + n * 0.01, right * w * 0.47 + UP * w * rng.randf_range(-0.25, 0.25), UP * w * 0.39, petal)
				_diamond(peak + n * 0.025 - (right + UP) * w * 0.36, right * w * 0.28, UP * w * 0.31, petal.darkened(0.12))
				_diamond(peak + n * 0.02 + (right + UP) * w * 0.36, right * w * 0.48, UP * w * 0.36, petal.lightened(0.145))


## Roof lantern with a scalloped parapet, projecting cornices and a glazed cap.
func tower(base: Vector3, height: float, width: float, stone: Color, glaze: Color) -> void:
	var top := base + UP * height
	mesh.push_box(base + UP * height * 0.5, Vector3(width, height, width), stone)
	for v: float in [0.0, -0.23, -2.65]:
		var w := width + (0.38 if v == 0.0 else 0.17)
		mesh.push_box(top + UP * v, Vector3(w, 0.13, w), glaze if v == -0.23 else IVORY)
	for n: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
		var x := UP.cross(n)
		var mid := top + n * (width * 0.5 + 0.025)
		for i in 3:
			var m := mid + x * (i - 1) * width * 0.248 - UP * 1.67
			var half := x * 0.32
			_panel(m, half, UP * 0.62, INK)
			mesh.push_tri(m + UP * 0.62 + half, m + UP * 0.62 - half, m + UP * 1.07, n, INK)
		for i in 5:
			mesh.push_box(mid + x * (i - 2) * width * 0.19 + UP * 0.18 - n * 0.135, Vector3(0.37, 0.42, 0.37), stone)
	mesh.push_box(top + UP * 0.61, Vector3(width * 0.52, 1.22, width * 0.52), IVORY)
	var a := width * 0.335
	for i in 4:
		var p := Vector3(a, 1.22, a).rotated(UP, i * PI * 0.5)
		var q := p.rotated(UP, PI * 0.5)
		mesh.push_tri(top + p, top + q, top + UP * 2.5, UP, glaze)
	mesh.push_box(top + UP * 2.625, Vector3(0.078, 0.60, 0.078), BRASS)


func fan(c: Vector3, right: Vector3) -> void:
	var n := right.cross(UP)
	var size := 0.202
	for i in 12:
		var a := TAU * i / 12
		var b := TAU * (i + 1) / 12
		var p := (right * cos(a) + UP * sin(a)) * size
		var q := (right * cos(b) + UP * sin(b)) * size
		mesh.push_quad(c + p, c + q, c + q * 0.88, c + p * 0.88, n, IVORY)
		if i % 2 == 0:
			mesh.push_tri(c + p * 0.81, c + q * 0.8, c + n * 0.021, n, Color("#8c9087"))
	_panel(c + n * 0.025, right * 0.035, UP * 0.035, SHADE)


func knocker(c: Vector3, right: Vector3) -> void:
	var n := right.cross(UP)
	var hub := c + n * 0.022
	_diamond(c, right * 0.117, UP * 0.156, Color("#534233"))
	_panel(hub, right * 0.044, UP * 0.043, BRASS)
	hub -= UP * 0.101
	for i in 12:
		var p := (right * cos(TAU * i / 12) + UP * sin(TAU * i / 12)) * 0.119
		var q := (right * cos(TAU * (i+1) / 12) + UP * sin(TAU * (i+1) / 12)) * 0.119
		mesh.push_quad(hub + p, hub + q, hub + q * 0.77 + n * 0.012, hub + p * 0.77 + n * 0.012, n, BRASS.lerp(SHADE, 0.37))


func mount(root: Node3D) -> void:
	var geo := MeshInstance3D.new()
	geo.name = "CourtyardDetails"
	geo.mesh = mesh.build()
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.albedo_color = Color("#c6c2bb")
	surface.roughness = 0.83
	geo.material_override = surface
	geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(geo)
