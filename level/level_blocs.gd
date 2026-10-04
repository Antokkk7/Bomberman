class_name LevelBlocs
extends Node3D

signal level_built
signal block_destroyed(cell: Vector2i, world_position: Vector3)
signal all_enemies_defeated

enum Cell { EMPTY, SOLID, BLOCK }

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

const PLAYER_SCENE: PackedScene = preload("res://Personnage/personnage.tscn")

const HEALTH_SCENE: PackedScene = preload("res://Personnage/Health.tscn")

## Distance minimale (en cases, Manhattan) entre un monstre et un spawn joueur
const ENEMY_MIN_DISTANCE_FROM_PLAYER := 3

## Espacement des cases (= scène)
@export var cell_size := 1.0
## Scène du monstre (par EnemySpawn)
@export var enemy_scene: PackedScene
## Texture du joueur 2 (ex: bomberPlayer2_Bomber2.png)
@export var player2_skin: Texture2D
## Durée de l'anim Victory avant l'écran de victoire
@export var victory_delay := 3.0
## Solo : hauteur de la caméra qui suit le joueur
@export var follow_camera_height := 6.0
## Solo : nombre de cases visibles en hauteur avant que la caméra puisse bouger
@export var follow_visible_rows := 8.0
## Vitesse de lissage du suivi
@export var follow_camera_smoothing := 6.0
@export_file("*.tscn") var victory_scene_path := "res://ui/victory_screen.tscn"

var _width := 0
var _height := 0
var _cells := PackedInt32Array()
var _block_nodes := {}  # cellule -> bloc
var _player_spawns := {}  # joueur (1-2) -> cellule
var _enemy_spawns: Array[Vector2i] = []
var _enemies_alive := 0
var _won := false
var _health_p1: Health
var _health_p2: Health

@onready var _blocks_root: Node3D = $Blocks
@onready var _spawns_root: Node3D = $Spawns
@onready var _camera: Camera3D = $Camera3D
@onready var _player: Node3D = get_node_or_null("Personnage")

# Caméra de suivi : solo uniquement
var _follow_camera := false


func _ready() -> void:
	add_to_group("level")
	add_child(BonusSpawner.new())
	_scan_scene()
	_setup_players()
	spawn_enemies()
	_setup_camera()
	level_built.emit()


func _setup_camera() -> void:
	_follow_camera = not GameMode.is_multiplayer and _camera != null and _player != null
	set_process(_follow_camera)
	if _follow_camera:
		_camera.position.y = follow_camera_height
		# FOV déduit de la zone voulue
		var half_h := follow_visible_rows * cell_size * 0.5
		_camera.fov = rad_to_deg(2.0 * atan(half_h / follow_camera_height))
		_update_camera(1.0)


func _process(delta: float) -> void:
	if not _follow_camera:
		return
	if not is_instance_valid(_player):
		return
	_update_camera(1.0 - exp(-follow_camera_smoothing * delta))

func _setup_players() -> void:
	_health_p1 = get_node_or_null("Health")

	if _player:
		_player.player_id = 1
		_player.PV = _health_p1
		_player.set_spawn_position(get_player_spawn_position(0))

	if not GameMode.is_multiplayer:
		return

	# =========================
	# HEALTH JOUEUR 2
	# =========================

	_health_p2 = HEALTH_SCENE.instantiate() as Health
	_health_p2.name = "HealthP2"
	_health_p2.player_label = "J2"

	$UI.add_child(_health_p2)

	_health_p2.position = Vector2(0, 60)
	_health_p2.visible = true
	_health_p2.z_index = 100

	# =========================
	# JOUEUR 2
	# =========================

	var player2 := PLAYER_SCENE.instantiate() as Player

	if player2 == null:
		push_error("Impossible de créer le joueur 2.")
		return

	player2.name = "Personnage2"
	player2.player_id = 2
	player2.PV = _health_p2

	add_child(player2)

	player2.scale = _player.scale

	# Skin différent pour le joueur 2
	if player2_skin:
		player2.apply_skin(player2_skin)
	else:
		push_warning("LevelBlocs: player2_skin n'est pas assigné, le joueur 2 a le skin du joueur 1")

	player2.set_spawn_position(get_player_spawn_position(1))

# Caméra vers le joueur
func _update_camera(weight: float) -> void:
	var target := to_local(_player.global_position)

	# Moitié de la zone visible
	var half_h := _camera.position.y * tan(deg_to_rad(_camera.fov) * 0.5)
	var vp := get_viewport().get_visible_rect().size
	var half_w := half_h * (vp.x / maxf(vp.y, 1.0))

	var max_x := maxf(_width * cell_size * 0.5 - half_w, 0.0)
	var max_z := maxf(_height * cell_size * 0.5 - half_h, 0.0)
	var goal := Vector2(clampf(target.x, -max_x, max_x), clampf(target.z, -max_z, max_z))

	_camera.position.x = lerpf(_camera.position.x, goal.x, weight)
	_camera.position.z = lerpf(_camera.position.z, goal.y, weight)


# Construit la grille et les spawns
func _scan_scene() -> void:
	var max_x := 0
	var max_y := 0
	var found: Array = []  # [Vector2i, Cell, Node]

	for child in _blocks_root.get_children():
		var parts := (child.name as String).split("_")
		if parts.size() != 3 or parts[0] != "Cell":
			continue
		var cx := int(parts[1])
		var cy := int(parts[2])
		var t: Cell = Cell.EMPTY
		if child.is_in_group("solid_wall"):
			t = Cell.SOLID
		elif child.is_in_group("destructible_block"):
			t = Cell.BLOCK
		found.append([Vector2i(cx, cy), t, child])
		max_x = maxi(max_x, cx)
		max_y = maxi(max_y, cy)

	_width = max_x + 1
	_height = max_y + 1
	_cells = PackedInt32Array()
	_cells.resize(_width * _height)
	_cells.fill(Cell.EMPTY)

	for f in found:
		var cell: Vector2i = f[0]
		var t: Cell = f[1]
		var node: Node3D = f[2]
		_set_cell(cell, t)
		if t == Cell.BLOCK:
			_block_nodes[cell] = node

	for child in _spawns_root.get_children():
		var n := child.name as String
		if n.begins_with("PlayerSpawn"):
			var idx := int(n.trim_prefix("PlayerSpawn"))
			_player_spawns[idx] = world_to_cell(child.global_position)
		elif n.begins_with("EnemySpawn"):
			_enemy_spawns.append(world_to_cell(child.global_position))


func spawn_enemies() -> void:
	if enemy_scene == null:
		push_warning("LevelBlocs: enemy_scene n'est pas assignée")
		return
	for cell in _enemy_spawns:
		if _is_too_close_to_player_spawn(cell):
			push_warning("LevelBlocs: EnemySpawn en %s trop proche d'un spawn joueur, ignoré" % cell)
			continue
		var enemy := enemy_scene.instantiate() as Monstre
		add_child(enemy)
		enemy.global_position = cell_to_world(cell)
		enemy.died.connect(_on_enemy_died)
		_enemies_alive += 1


func _is_too_close_to_player_spawn(cell: Vector2i) -> bool:
	for p_cell in _player_spawns.values():
		var d: Vector2i = (cell - p_cell).abs()
		if d.x + d.y < ENEMY_MIN_DISTANCE_FROM_PLAYER:
			return true
	return false


func _on_enemy_died() -> void:
	_enemies_alive -= 1
	if _enemies_alive > 0 or _won:
		return
	var players := find_children("*", "Player", true, false)
	# si le joueur est mort en même temps, déjà skill issue et écran de défaite
	for p in players:
		if p.is_dead():
			return
	_won = true
	all_enemies_defeated.emit()
	for p in players:
		p.start_victory()
	await get_tree().create_timer(victory_delay).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file(victory_scene_path)


# Remet les blocs détruits en place
func reset_blocks() -> void:
	for cell in _block_nodes.keys():
		var node: StaticBody3D = _block_nodes[cell]
		if not is_instance_valid(node):
			continue
		_set_cell(cell, Cell.BLOCK)
		var mesh := node.get_node_or_null("Mesh") as Node3D
		var shape := node.get_node_or_null("Shape") as CollisionShape3D
		if mesh:
			mesh.visible = true
			mesh.scale = Vector3.ONE
		if shape:
			shape.disabled = false


func build() -> void:
	reset_blocks()


# --- coordonnées ---

func cell_to_local(cell: Vector2i) -> Vector3:
	return Vector3(
		(cell.x - (_width - 1) * 0.5) * cell_size,
		0.0,
		(cell.y - (_height - 1) * 0.5) * cell_size)


func cell_to_world(cell: Vector2i) -> Vector3:
	return to_global(cell_to_local(cell))


func world_to_cell(world_position: Vector3) -> Vector2i:
	var l := to_local(world_position)
	return Vector2i(
		floori(l.x / cell_size + _width * 0.5),
		floori(l.z / cell_size + _height * 0.5))


func snap_to_cell_center(world_position: Vector3) -> Vector3:
	return cell_to_world(world_to_cell(world_position))


# --- infos sur la grille ---

func get_size() -> Vector2i:
	return Vector2i(_width, _height)


func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _width and cell.y < _height


func get_cell(cell: Vector2i) -> Cell:
	if not is_in_bounds(cell):
		return Cell.SOLID
	return _cells[cell.y * _width + cell.x] as Cell


func is_walkable(cell: Vector2i) -> bool:
	return get_cell(cell) == Cell.EMPTY


func is_solid(cell: Vector2i) -> bool:
	return get_cell(cell) == Cell.SOLID


func is_destructible(cell: Vector2i) -> bool:
	return get_cell(cell) == Cell.BLOCK


func get_walkable_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in _height:
		for x in _width:
			if _cells[y * _width + x] == Cell.EMPTY:
				result.append(Vector2i(x, y))
	return result


func count_blocks() -> int:
	var n := 0
	for c in _cells:
		if c == Cell.BLOCK:
			n += 1
	return n


func has_player_spawn(player_index: int) -> bool:
	return _player_spawns.has(player_index + 1)


func get_player_spawn_cell(player_index: int) -> Vector2i:
	if not _player_spawns.has(player_index + 1):
		push_warning("LevelBlocs: PlayerSpawn%d introuvable, spawn par défaut en (1,1)" % (player_index + 1))
	return _player_spawns.get(player_index + 1, Vector2i(1, 1))


func get_player_spawn_position(player_index: int) -> Vector3:
	return cell_to_world(get_player_spawn_cell(player_index))


func get_enemy_spawn_cells() -> Array[Vector2i]:
	return _enemy_spawns


# --- destruction / explosions ---

func destroy_block(cell: Vector2i) -> bool:
	if get_cell(cell) != Cell.BLOCK:
		return false
	_set_cell(cell, Cell.EMPTY)
	var node: StaticBody3D = _block_nodes.get(cell, null)
	if is_instance_valid(node):
		_animate_destroy(node)
	block_destroyed.emit(cell, cell_to_world(cell))
	return true


func get_explosion_cells(origin: Vector2i, blast_range: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if get_cell(origin) == Cell.SOLID:
		return result
	result.append(origin)
	for dir in DIRECTIONS:
		for step in range(1, blast_range + 1):
			var c := origin + dir * step
			var t := get_cell(c)
			if t == Cell.SOLID:
				break
			result.append(c)
			if t == Cell.BLOCK:
				break
	return result


func explode(origin: Vector2i, blast_range: int) -> Array[Vector2i]:
	var cells := get_explosion_cells(origin, blast_range)
	for c in cells:
		destroy_block(c)
	return cells


# le bloc est caché et non supprimé, pour pouvoir le remettre avec reset_blocks()
func _animate_destroy(node: StaticBody3D) -> void:
	var shape := node.get_node_or_null("Shape") as CollisionShape3D
	if shape:
		shape.set_deferred("disabled", true)
	var mesh := node.get_node_or_null("Mesh") as Node3D
	if mesh:
		var tw := create_tween()
		tw.tween_property(mesh, "scale", Vector3.ONE * 0.05, 0.15)
		tw.tween_callback(func():
			if is_instance_valid(mesh):
				mesh.visible = false)


func _set_cell(cell: Vector2i, type: Cell) -> void:
	_cells[cell.y * _width + cell.x] = type
