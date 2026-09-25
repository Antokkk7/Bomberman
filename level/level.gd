class_name Level
extends Node3D

# le terrain du bomberman en  3D , il y a aussi une dossier de test si necessaire
# grille de base : Vector2i(x, y), (0,0) = en haut a gauche
# x va vers +X et y vers +Z (jsp pourquoi mais ca marche comme ca)
# tout est centre sur le node Level, du coup si on bouge/scale le node
# (genre pour la VR sur une table) ca reste cohérent tant qu'on utilise
# cell_to_world() et world_to_cell() et pas des calculs a la main

# signal envoyé quand la map est generee (utile si vous voulez faire un truc après)
signal level_built
# signal envoyé quand un bloc destructible explose -> pratique pour spawn les bonus dessus
signal block_destroyed(cell: Vector2i, world_position: Vector3)

enum Cell { EMPTY, SOLID, BLOCK }

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const WORLD_LAYER_MASK := 1  # layer 1 = "world" dans project.godot

@export_group("Grid")
@export var grid_size := Vector2i(19, 15)  # que si pas de custom_layout, sinon ignoré
@export var cell_size := 1.0
@export_range(0.0, 1.0, 0.05) var block_density := 0.75  # proba qu'une case vide devienne un bloc cassable
@export var random_seed := 0  # 0 = random a chaque fois, sinon meme map à chaque run (pratique pour debug)
@export var custom_layout: PackedStringArray = PackedStringArray()  # cf README pour les caractères
@export var build_on_ready := true

@export_group("Colors")
@export var floor_color_a := Color("5f9e4a")
@export var floor_color_b := Color("6bb055")
@export var solid_color := Color("4a4f5c")
@export var block_color := Color("c9863a")
@export var base_color := Color("2b2b33")

var _width := 0
var _height := 0
var _cells := PackedInt32Array()
var _block_nodes := {}      # Vector2i -> StaticBody3D
var _player_spawns := {}    # numero joueur (1..4) -> Vector2i
var _enemy_spawns: Array[Vector2i] = []
var _rng := RandomNumberGenerator.new()
var _root: Node3D  # contient tout ce qui est généré, pour pouvoir tout clear() d'un coup

var _solid_mesh: BoxMesh
var _block_mesh: BoxMesh
var _solid_mat: StandardMaterial3D
var _block_mat: StandardMaterial3D
var _floor_mat_a: StandardMaterial3D
var _floor_mat_b: StandardMaterial3D


func _ready() -> void:
	add_to_group("level")
	if build_on_ready:
		build()


# ---------------------------------------------------------------------------
# generation
# ---------------------------------------------------------------------------

# (re)genere toute la map, on peut la rappeler pour recommencer une partie
func build() -> void:
	clear()
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()
	var layout := custom_layout if not custom_layout.is_empty() else _default_layout()
	_parse_layout(layout)
	_prepare_resources()
	_build_visuals()
	level_built.emit()


# enleve tout ce qui a ete généré (pour rebuild proprement)
func clear() -> void:
	if is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_root = null
	_block_nodes.clear()
	_player_spawns.clear()
	_enemy_spawns.clear()
	_cells = PackedInt32Array()
	_width = 0
	_height = 0


# genere une map "classique" si le prof euh je veux dire si personne
# n'a fourni de custom_layout : contour de murs + piliers + blocs random
func _default_layout() -> PackedStringArray:
	var w := maxi(grid_size.x, 5)
	var h := maxi(grid_size.y, 5)
	var chars := PackedStringArray()
	chars.resize(w * h)
	for y in h:
		for x in w:
			var is_border := x == 0 or y == 0 or x == w - 1 or y == h - 1
			var is_pillar := x % 2 == 0 and y % 2 == 0  # les piliers indestructibles genre bomberman classique
			chars[y * w + x] = "#" if (is_border or is_pillar) else "?"

	# spawns: P1 en haut a gauche, P2 en bas a droite, ennemis dans les 2 autres coins + centre
	var markers := {
		Vector2i(1, 1): "1",
		Vector2i(w - 2, h - 2): "2",
		Vector2i(w - 2, 1): "E",
		Vector2i(1, h - 2): "E",
		Vector2i(floori(w * 0.5), floori(h * 0.5)): "E",
	}
	# on degage un petit espace autour de chaque spawn sinon on peut spawn coincé, c'est nul
	var offsets: Array[Vector2i] = [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for key in markers:
		var spawn: Vector2i = key
		for offset in offsets:
			var c := spawn + offset
			if chars[c.y * w + c.x] == "?":
				chars[c.y * w + c.x] = "."
		chars[spawn.y * w + spawn.x] = markers[key]

	var rows := PackedStringArray()
	for y in h:
		rows.append("".join(chars.slice(y * w, (y + 1) * w)))
	return rows


# transforme le tableau de strings en grille de Cell (EMPTY/SOLID/BLOCK)
# + recupere les spawns au passage
func _parse_layout(layout: PackedStringArray) -> void:
	_height = layout.size()
	_width = 0
	for row in layout:
		_width = maxi(_width, row.length())
	_cells.resize(_width * _height)
	_cells.fill(Cell.EMPTY)

	for y in _height:
		var row: String = layout[y]
		for x in _width:
			var ch := "#"   # si la ligne est trop courte on met un mur, mieux que planter
			if x < row.length():
				ch = row[x]
			var c := Vector2i(x, y)
			if ch == "#":
				_set_cell(c, Cell.SOLID)
			elif ch == "+":
				_set_cell(c, Cell.BLOCK)
			elif ch == "?":
				if _rng.randf() < block_density:
					_set_cell(c, Cell.BLOCK)
			elif ch in ["1", "2", "3", "4"]:
				_player_spawns[int(ch)] = c
			elif ch == "E":
				_enemy_spawns.append(c)


func _prepare_resources() -> void:
	# on cree les meshs/materiaux une fois, pas a chaque case (osef des perfs mais bon)
	_solid_mesh = BoxMesh.new()
	_solid_mesh.size = Vector3.ONE * cell_size
	_block_mesh = BoxMesh.new()
	_block_mesh.size = Vector3.ONE * cell_size * 0.92  # un chouilla plus petit que le mur, ca fait moins "mur"
	_solid_mat = _make_mat(solid_color)
	_block_mat = _make_mat(block_color)
	_floor_mat_a = _make_mat(floor_color_a)
	_floor_mat_b = _make_mat(floor_color_b)


func _make_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m


# construit tous les node3D visibles (sol, murs, blocs, socle)
func _build_visuals() -> void:
	_root = Node3D.new()
	_root.name = "Generated"
	add_child(_root)

	var cs := cell_size
	var size_x := _width * cs
	var size_z := _height * cs

	# le petit socle en dessous, juste pour que ca fasse moins "flottant"
	var base := MeshInstance3D.new()
	base.name = "Base"
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(size_x + cs, cs * 0.3, size_z + cs)
	base.mesh = base_mesh
	base.material_override = _make_mat(base_color)
	base.position = Vector3(0, -cs * 0.25, 0)
	_root.add_child(base)

	# un seul gros collider pour le sol, pas la peine d'en faire un par case
	var floor_body := StaticBody3D.new()
	floor_body.name = "FloorBody"
	floor_body.collision_layer = WORLD_LAYER_MASK
	floor_body.collision_mask = 0
	floor_body.position = Vector3(0, -cs * 0.25, 0)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(size_x, cs * 0.5, size_z)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	_root.add_child(floor_body)

	# les tuiles du sol en damier + les murs/blocs
	var tile_mesh := BoxMesh.new()
	tile_mesh.size = Vector3(cs, cs * 0.1, cs)
	for y in _height:
		for x in _width:
			var c := Vector2i(x, y)
			var t := get_cell(c)
			if t == Cell.SOLID:
				_make_wall(c, _solid_mesh, _solid_mat, "solid_wall")
				continue
			var tile := MeshInstance3D.new()
			tile.mesh = tile_mesh
			tile.material_override = _floor_mat_a if (x + y) % 2 == 0 else _floor_mat_b
			tile.position = cell_to_local(c) + Vector3(0, -cs * 0.05, 0)
			_root.add_child(tile)
			if t == Cell.BLOCK:
				_block_nodes[c] = _make_wall(c, _block_mesh, _block_mat, "destructible_block")


func _make_wall(cell: Vector2i, mesh_res: Mesh, mat: Material, group: StringName) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Cell_%d_%d" % [cell.x, cell.y]
	body.collision_layer = WORLD_LAYER_MASK
	body.collision_mask = 0
	body.position = cell_to_local(cell) + Vector3(0, cell_size * 0.5, 0)
	body.set_meta("cell", cell)  # pratique si un jour on veut retrouver la case depuis le body
	body.add_to_group(group)

	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * cell_size
	shape.shape = box
	body.add_child(shape)

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh_res
	mi.material_override = mat
	body.add_child(mi)

	_root.add_child(body)
	return body


# ---------------------------------------------------------------------------
# coordonnées (a utiliser plutot que de recalculer a la main dans vos scripts)
# ---------------------------------------------------------------------------

# centre de la case en coordonnées locales (y=0 = niveau du sol)
func cell_to_local(cell: Vector2i) -> Vector3:
	return Vector3(
		(cell.x - (_width - 1) * 0.5) * cell_size,
		0.0,
		(cell.y - (_height - 1) * 0.5) * cell_size)


# centre de la case en coordonnées monde
func cell_to_world(cell: Vector2i) -> Vector3:
	return to_global(cell_to_local(cell))


# donne la case qui contient une position du monde
func world_to_cell(world_position: Vector3) -> Vector2i:
	var l := to_local(world_position)
	return Vector2i(
		floori(l.x / cell_size + _width * 0.5),
		floori(l.z / cell_size + _height * 0.5))


# aligne une position sur le centre de sa case (utile pour poser une bombe pile au milieu)
func snap_to_cell_center(world_position: Vector3) -> Vector3:
	return cell_to_world(world_to_cell(world_position))


# ---------------------------------------------------------------------------
# infos sur la grille
# ---------------------------------------------------------------------------

func get_size() -> Vector2i:
	return Vector2i(_width, _height)


func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _width and cell.y < _height


# hors de la grille = considéré comme un mur (comme ca pas besoin de check is_in_bounds partout)
func get_cell(cell: Vector2i) -> Cell:
	if not is_in_bounds(cell):
		return Cell.SOLID
	return _cells[cell.y * _width + cell.x] as Cell


# true si le terrain est libre (pas de mur, pas de bloc). ca compte pas les bombes/joueurs/ennemis,
# ca c'est a vous de le gérer dans vos scripts (voir le README pour l'histoire des occupations)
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
	return _block_nodes.size()


# player_index commence a 0 (0 = joueur 1, 1 = joueur 2...)
func has_player_spawn(player_index: int) -> bool:
	return _player_spawns.has(player_index + 1)


func get_player_spawn_cell(player_index: int) -> Vector2i:
	return _player_spawns.get(player_index + 1, Vector2i(1, 1))


func get_player_spawn_position(player_index: int) -> Vector3:
	return cell_to_world(get_player_spawn_cell(player_index))


# cases ou les ennemis doivent spawn, touchez pas au tableau retourné please
func get_enemy_spawn_cells() -> Array[Vector2i]:
	return _enemy_spawns


# ---------------------------------------------------------------------------
# destruction / explosions
# ---------------------------------------------------------------------------

# detruit le bloc a cette case, retourne false si y'avait rien
func destroy_block(cell: Vector2i) -> bool:
	if get_cell(cell) != Cell.BLOCK:
		return false
	_set_cell(cell, Cell.EMPTY)
	var body = _block_nodes.get(cell, null) as Node3D
	_block_nodes.erase(cell)
	if is_instance_valid(body):
		_animate_destroy(body)
	block_destroyed.emit(cell, cell_to_world(cell))
	return true


# calcule les cases touchées par une explosion en croix, SANS modifier la map
# (utile pour prévisualiser ou pour faire les dégats sans forcément casser les blocs)
# ca s'arrete sur les murs indestructibles, et un bloc destructible est inclus
# (il prend le coup) mais bloque la suite de la propagation
func get_explosion_cells(origin: Vector2i, blast_range: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if get_cell(origin) == Cell.SOLID:
		return result  # bon normalement ca arrive pas mais on sait jamais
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


# pareil que au dessus mais en plus ca detruit direct les blocs touchés
# retourne les cases touchées pour que vous puissiez faire perdre une vie aux joueurs/ennemis dessus
func explode(origin: Vector2i, blast_range: int) -> Array[Vector2i]:
	var cells := get_explosion_cells(origin, blast_range)
	for c in cells:
		destroy_block(c)
	return cells


# petite anim quand un bloc se fait détruire, rien de fou
func _animate_destroy(body: Node3D) -> void:
	body.remove_from_group("destructible_block")
	var shape := body.get_node_or_null("Shape") as CollisionShape3D
	if shape:
		shape.set_deferred("disabled", true)
	var tw := create_tween()
	var mesh := body.get_node_or_null("Mesh") as Node3D
	if mesh:
		tw.tween_property(mesh, "scale", Vector3.ONE * 0.05, 0.15)
	tw.tween_callback(func():
		if is_instance_valid(body):
			body.queue_free())


func _set_cell(cell: Vector2i, type: Cell) -> void:
	_cells[cell.y * _width + cell.x] = type
