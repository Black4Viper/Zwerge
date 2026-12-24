extends Node3D
## Ein Voxel-Chunk, in den man per Linksklick graben kann (Godot 4).

const SX := 48            # Breite in Voxeln
const SY := 32            # Höhe
const SZ := 8             # Tiefe
const VOXEL := 0.25       # Kantenlänge eines Voxels
const DIG_RADIUS := 3     # Grabradius in Voxeln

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
	var surface := SY - 6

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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit = _raycast(event.position)
		if hit != null:
			_dig(hit)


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


func _dig(center: Vector3i) -> void:
	var r := DIG_RADIUS
	for x in range(-r, r + 1):
		for y in range(-r, r + 1):
			for z in range(-r, r + 1):
				var offset := Vector3i(x, y, z)
				var p := center + offset
				if _inside(p) and offset.length_squared() <= r * r:
					voxels[_index(p)] = AIR
	_build_mesh()
