extends Node3D
## Voxelwelt und Steuerung der Zwerge (Godot 4).

const SX := 48            # Breite in Voxeln
const SY := 32            # Höhe
const SZ := 8             # Tiefe
const VOXEL := 0.25       # Kantenlänge eines Voxels
const CELL := 4           # Voxel pro Wegfeld (1 Meter)
const DIRS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i(0, 1), Vector2i(0, -1)]
const Dwarf := preload("res://dwarf.gd")

const AIR := 0
const EARTH := 1
const STONE := 2
const GRASS := 3

const COLORS := {
	EARTH: Color(0.47, 0.31, 0.18),
	STONE: Color(0.45, 0.45, 0.48),
	GRASS: Color(0.30, 0.55, 0.22),
}

# Richtung -> vier Ecken, von außen gesehen im Uhrzeigersinn
const FACES := {
	Vector3i(0, 0, 1): [Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1), Vector3(0, 0, 1)],
	Vector3i(0, 0, -1): [Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)],
	Vector3i(1, 0, 0): [Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)],
	Vector3i(-1, 0, 0): [Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1), Vector3(0, 0, 0)],
	Vector3i(0, 1, 0): [Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)],
	Vector3i(0, -1, 0): [Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0)],
}

var voxels := PackedByteArray()
var mesh_instance := MeshInstance3D.new()
var camera := Camera3D.new()
var dwarves: Array = []
var selected := 0
var marks := Node3D.new()


func _ready() -> void:
	_generate()

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	mesh_instance.material_override = material
	add_child(mesh_instance)

	add_child(camera)
	camera.fov = 40.0
	camera.position = Vector3(6, 6, 16)
	camera.look_at(Vector3(6, 4, 1))

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)

	_build_mesh()
	add_child(marks)

	var colors := [Color(0.8, 0.15, 0.15), Color(0.15, 0.35, 0.8), Color(0.2, 0.6, 0.25)]
	for i in 3:
		var d = Dwarf.new()
		add_child(d)
		d.setup(self, Vector2i(3 + i * 3, 6), colors[i])
		dwarves.append(d)
	_select(0)

	var ui := CanvasLayer.new()
	var label := Label.new()
	label.position = Vector2(12, 8)
	label.text = "Linksklick / 1-3 / Tab: Zwerg wählen\nRechtsklick: graben oder hinlaufen (Umschalt: anhängen)\nWASD / Pfeile: selbst steuern\nLeertaste: anhalten"
	ui.add_child(label)
	add_child(ui)


func _index(p: Vector3i) -> int:
	return p.x + SX * (p.y + SY * p.z)


func _inside(p: Vector3i) -> bool:
	return p.x >= 0 and p.x < SX and p.y >= 0 and p.y < SY and p.z >= 0 and p.z < SZ


func _is_solid(p: Vector3i) -> bool:
	return _inside(p) and voxels[_index(p)] != AIR


func _generate() -> void:
	voxels.resize(SX * SY * SZ)  # alles beginnt als Luft
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	var surface := SY - 8

	for x in SX:
		for y in surface:
			for z in SZ:
				var type := EARTH
				if y == surface - 1:
					type = GRASS
				elif noise.get_noise_3d(x, y, z) > 0.25:
					type = STONE
				voxels[_index(Vector3i(x, y, z))] = type


func _build_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face_count := 0

	for x in SX:
		for y in SY:
			for z in SZ:
				var p := Vector3i(x, y, z)
				if not _is_solid(p):
					continue
				for dir in FACES:
					if _is_solid(p + dir):
						continue  # verdeckte Flächen weglassen
					var c: Array = FACES[dir]
					st.set_color(COLORS[voxels[_index(p)]])
					st.set_normal(Vector3(dir))
					for i in [0, 1, 2, 0, 2, 3]:
						st.add_vertex((Vector3(p) + c[i]) * VOXEL)
					face_count += 1

	mesh_instance.mesh = st.commit() if face_count > 0 else null


func cell_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, c.y, 1.0)


func _cell_inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < SX / CELL and c.y >= 0 and c.y < SY / CELL


func is_cell_solid(c: Vector2i) -> bool:
	if not _cell_inside(c):
		return false
	for x in CELL:
		for y in CELL:
			for z in SZ:
				if _is_solid(Vector3i(c.x * CELL + x, c.y * CELL + y, z)):
					return true
	return false


# Zwerge können klettern: Sie brauchen Luft und irgendwo daneben Halt
func is_walkable(c: Vector2i) -> bool:
	if not _cell_inside(c) or is_cell_solid(c):
		return false
	for x in range(-1, 2):
		for y in range(-1, 2):
			if c.y + y < 0 or is_cell_solid(c + Vector2i(x, y)):
				return true
	return false


# Breitensuche bis zum nächsten erreichbaren Ziel
func find_path(start: Vector2i, goals: Array[Vector2i]) -> Array[Vector2i]:
	var came := {start: start}
	var open: Array[Vector2i] = [start]
	var path: Array[Vector2i] = []
	while not open.is_empty():
		var c: Vector2i = open.pop_front()
		if c in goals:
			while c != start:
				path.push_front(c)
				c = came[c]
			return path
		for d in DIRS:
			var n := c + d
			if not came.has(n) and is_walkable(n):
				came[n] = c
				open.append(n)
	return path


func dig_cell(c: Vector2i) -> void:
	for x in CELL:
		for y in CELL:
			for z in SZ:
				voxels[_index(Vector3i(c.x * CELL + x, c.y * CELL + y, z))] = AIR
	_build_mesh()


func _select(i: int) -> void:
	selected = i
	for n in dwarves.size():
		dwarves[n].marker.visible = n == i


# Feld unter dem Mauszeiger (fester Voxel, sonst die Ebene der Zwerge)
func _cell_at(mouse_pos: Vector2) -> Vector2i:
	var hit = _raycast(mouse_pos)
	if hit != null:
		return Vector2i(hit.x / CELL, hit.y / CELL)
	var origin := to_local(camera.project_ray_origin(mouse_pos))
	var direction := camera.project_ray_normal(mouse_pos)
	var p := origin + direction * ((1.0 - origin.z) / direction.z)
	return Vector2i(floori(p.x), floori(p.y))


# Gelbe Rahmen für offene Grabaufträge
func _process(_delta: float) -> void:
	for m in marks.get_children():
		m.free()
	for d in dwarves:
		for job in d.jobs:
			if job.dig:
				var m := MeshInstance3D.new()
				var mesh := BoxMesh.new()
				mesh.size = Vector3(0.95, 0.95, 0.05)
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(1, 0.9, 0, 0.35)
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mesh.material = mat
				m.mesh = mesh
				m.position = cell_pos(job.cell) + Vector3(0, 0.5, 1.05)
				marks.add_child(m)


func _unhandled_input(event: InputEvent) -> void:
	var dwarf = dwarves[selected]
	if event is InputEventMouseButton and event.pressed:
		var c := _cell_at(event.position)
		if event.button_index == MOUSE_BUTTON_LEFT:
			for i in dwarves.size():
				if dwarves[i].cell == c:
					_select(i)
		elif event.button_index == MOUSE_BUTTON_RIGHT and _cell_inside(c):
			dwarf.order(is_cell_solid(c), c, not event.shift_pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		var dir := Vector2i.ZERO
		match event.keycode:
			KEY_1, KEY_2, KEY_3: _select(event.keycode - KEY_1)
			KEY_TAB: _select((selected + 1) % dwarves.size())
			KEY_SPACE: dwarf.stop()
			KEY_A, KEY_LEFT: dir = Vector2i.LEFT
			KEY_D, KEY_RIGHT: dir = Vector2i.RIGHT
			KEY_W, KEY_UP: dir = Vector2i(0, 1)
			KEY_S, KEY_DOWN: dir = Vector2i(0, -1)
		var next: Vector2i = dwarf.cell + dir
		if dir != Vector2i.ZERO and _cell_inside(next):
			dwarf.order(is_cell_solid(next), next, true)


# Läuft in kleinen Schritten den Mausstrahl entlang bis zum ersten festen Voxel
func _raycast(mouse_pos: Vector2) -> Variant:
	var origin := to_local(camera.project_ray_origin(mouse_pos))
	var direction := camera.project_ray_normal(mouse_pos)
	var t := 0.0
	while t < 40.0:
		var p := Vector3i(((origin + direction * t) / VOXEL).floor())
		if _is_solid(p):
			return p
		t += VOXEL * 0.1
	return null
