class_name LevelBlocs
extends Node3D



signal level_built
signal block_destroyed(cell: Vector2i, world_position: Vector3)

enum Cell { EMPTY, SOLID, BLOCK }

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

@export var cell_size := 1.0  # doit correspondre a l'espacement utilisé quand la scene a été construite

var _width := 0
var _height := 0
var _cells := PackedInt32Array()
var _block_nodes := {}      # Vector2i -> StaticBody3D (TOUS les blocs cassables, meme deja détruits)
var _player_spawns := {}    # numero joueur (1..4) -> Vector2i
var _enemy_spawns: Array[Vector2i] = []

@onready var _blocks_root: Node3D = $Blocks
@onready var _spawns_root: Node3D = $Spawns


func _ready() -> void:
	add_to_group("level")
	_scan_scene()
	level_built.emit()



# lecture de la scene 
# regarde tout ce qui est deja pose sous Blocks/ et Spawns/ et en deduit
# la grille logique + les points de spawn. c'est appelé une fois au _ready
func _scan_scene() -> void:
	var max_x := 0
	var max_y := 0
	var found: Array = []  # [Vector2i, Cell, Node]

	for child in _blocks_root.get_children():
		var parts := (child.name as String).split("_")
		if parts.size() != 3 or parts[0] != "Cell":
			continue  # au cas ou quelqu'un rajoute un node a la main avec un autre nom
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
			_block_nodes[cell] = node  # on garde meme apres destruction, pour pouvoir reset()

	for child in _spawns_root.get_children():
		var n := child.name as String
		if n.begins_with("PlayerSpawn"):
			var idx := int(n.trim_prefix("PlayerSpawn"))
			_player_spawns[idx] = world_to_cell(child.global_position)
		elif n.begins_with("EnemySpawn"):
			_enemy_spawns.append(world_to_cell(child.global_position))


# remet tous les blocs cassés en place (pour recommencer une partie sans
# recharger toute la scene). l'autre version appelait ca "build()", on
# garde le meme nom en alias plus bas pour pas casser vos scripts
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



# coordonnées (identique a l'autre version)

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


# infos sur la grille 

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
	return _player_spawns.get(player_index + 1, Vector2i(1, 1))


func get_player_spawn_position(player_index: int) -> Vector3:
	return cell_to_world(get_player_spawn_cell(player_index))


func get_enemy_spawn_cells() -> Array[Vector2i]:
	return _enemy_spawns



# destruction / explosions (identique niveau logique, mais on cache/désactive
# le vrai node au lieu d'en générer/supprimer un)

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


# ici pas de queue_free, on desactive juste, comme ca reset_blocks() peut
# tout remettre en place plus tard sans avoir a re-instancier des scenes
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
