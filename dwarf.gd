extends Node3D
## Ein Zwerg: arbeitet seine Aufträge der Reihe nach ab.

const SPEED := 2.5
const DIG_TIME := 1.2

var world
var cell: Vector2i
var path: Array[Vector2i] = []
var jobs: Array = []        # {"dig": bool, "cell": Vector2i}
var progress := 0.0
var wait := 0.0
var marker: MeshInstance3D


func setup(w, start: Vector2i, color: Color) -> void:
	world = w
	cell = start
	position = world.cell_pos(cell)
	_box(Vector3(0.45, 0.5, 0.35), Vector3(0, 0.25, 0), color)              # Körper
	_box(Vector3(0.3, 0.25, 0.3), Vector3(0, 0.62, 0), Color(0.9, 0.7, 0.55))  # Kopf
	_box(Vector3(0.3, 0.2, 0.1), Vector3(0, 0.48, 0.19), Color(0.75, 0.35, 0.1))  # Bart
	marker = _box(Vector3(0.15, 0.15, 0.15), Vector3(0, 1.0, 0), Color.YELLOW)
	marker.visible = false


func _box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	add_child(m)
	return m


func order(dig: bool, target: Vector2i, replace: bool) -> void:
	if replace:
		jobs.clear()
		path = path.slice(0, 1)  # laufenden Schritt noch beenden
		progress = 0.0
	jobs.append({"dig": dig, "cell": target})
	wait = 0.0


func stop() -> void:
	jobs.clear()
	path = path.slice(0, 1)


func _process(delta: float) -> void:
	if not path.is_empty():
		var goal: Vector3 = world.cell_pos(path[0])
		position = position.move_toward(goal, SPEED * delta)
		if position == goal:
			cell = path.pop_front()
		return
	wait -= delta
	if jobs.is_empty() or wait > 0.0:
		return

	var job: Dictionary = jobs[0]
	var target: Vector2i = job.cell
	if job.dig:
		if not world.is_cell_solid(target):
			jobs.pop_front()
		elif (target - cell).length_squared() == 1:
			progress += delta
			if progress >= DIG_TIME:
				world.dig_cell(target)
				jobs.pop_front()
				progress = 0.0
		else:
			var goals: Array[Vector2i] = []
			for d in world.DIRS:
				goals.append(target + d)
			path = world.find_path(cell, goals)
			if path.is_empty():  # noch nicht erreichbar: später erneut
				jobs.push_back(jobs.pop_front())
				wait = 0.5
	else:
		if cell != target:
			path = world.find_path(cell, [target] as Array[Vector2i])
		if path.is_empty():
			jobs.pop_front()
