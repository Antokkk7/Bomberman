extends Area3D
class_name Bomb

@export var fuse_time: float = 3.0
## Portée en nombre de cases
@export var explosion_range: int = 2
## Utilisé seulement si aucun LevelBlocs n'est trouvé
@export var cell_size: float = 0.5
@export var damage: int = 1
## Taille du modèle par rapport à une case
@export var model_size_ratio: float = 0.8
@export var explosion_effect_scene: PackedScene = preload("res://bombe/explosion_fx.tscn")
@export var explosion_effect_height: float = 1.0
## Délai de propagation entre deux cases
@export var spread_delay_per_cell: float = 0.07
## Vitesse de la bombe après un coup de pied (unités par seconde)
@export var kick_speed: float = 6.0

var owner_player: Node = null

@onready var timer: Timer = $bomb_timer
@onready var mesh: Node3D = $Visual
@onready var collision: CollisionShape3D = $CollisionShape3D

var _has_exploded: bool = false
# Le poseur peut sortir de la case sans être bloqué
var _bodies_allowed_through: Array = []
var _sliding: bool = false
var _slide_dir: Vector3 = Vector3.ZERO
var _slide_target: Vector3 = Vector3.ZERO

func _ready() -> void:
	add_to_group("bombs")

	# Remonte la bombe pour qu'elle repose sur le sol
	if collision and collision.shape is SphereShape3D:
		var r: float = (collision.shape as SphereShape3D).radius
		global_transform.origin.y += r

	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	if owner_player:
		_bodies_allowed_through.append(owner_player)

	timer.wait_time = fuse_time
	timer.one_shot = true
	timer.timeout.connect(_on_timeout)
	timer.start()

	_fit_model()
	_pulse_animation()

# Redimensionne et centre le modèle pour qu'il tienne dans une case
func _fit_model() -> void:
	if mesh == null or mesh.get_child_count() == 0:
		return
	var model := mesh.get_child(0) as Node3D
	if model == null:
		return

	var bounds := AABB()
	var has_bounds := false
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var rel: Transform3D = model.global_transform.affine_inverse() * m.global_transform
		var box: AABB = rel * m.get_aabb()
		bounds = box if not has_bounds else bounds.merge(box)
		has_bounds = true
	if not has_bounds:
		return

	var unit: float = cell_size
	var level := _get_level()
	if level:
		unit = level.cell_size
	var biggest: float = maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if biggest <= 0.0:
		return
	var s: float = unit * model_size_ratio / biggest
	model.scale = Vector3.ONE * s
	model.position = -bounds.get_center() * s

func _pulse_animation() -> void:
	if mesh == null:
		return
	var tween := create_tween()
	tween.set_loops()
	tween.tween_property(mesh, "scale", Vector3(1.15, 1.15, 1.15), 0.3)
	tween.tween_property(mesh, "scale", Vector3(1.0, 1.0, 1.0), 0.3)

## Envoie la bombe en glissant dans la direction donnée, jusqu'à un obstacle
func kick(direction: Vector3) -> void:
	if _has_exploded or _sliding:
		return
	direction.y = 0.0
	if direction.length() < 0.001:
		return
	_slide_dir = direction.normalized()
	var next := global_position + _slide_dir * cell_size
	if _is_blocked_at(next):
		return
	_slide_target = next
	_sliding = true

func _physics_process(delta: float) -> void:
	if not _sliding:
		return
	global_position = global_position.move_toward(_slide_target, kick_speed * delta)
	if global_position.distance_to(_slide_target) < 0.001:
		global_position = _slide_target
		var next := global_position + _slide_dir * cell_size
		if _is_blocked_at(next):
			_sliding = false
		else:
			_slide_target = next

# Mur, bloc, autre bombe ou personnage/monstre à cette position
func _is_blocked_at(pos: Vector3) -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = cell_size * 0.3
	params.shape = shape
	params.transform = Transform3D(Basis(), pos)
	params.collide_with_areas = true
	params.collide_with_bodies = true
	params.exclude = [self]
	for result in get_world_3d().direct_space_state.intersect_shape(params, 8):
		var c = result.collider
		if c.is_in_group("solid_wall") or c.is_in_group("destructible_block") \
				or c.is_in_group("bombs") or c is CharacterBody3D:
			return true
	return false

func _on_body_entered(body: Node3D) -> void:
	if _has_exploded:
		return
	if body in _bodies_allowed_through:
		return
	_block_body(body)

func _on_body_exited(body: Node3D) -> void:
	# Une fois sorti, le poseur est bloqué comme les autres
	if body in _bodies_allowed_through:
		_bodies_allowed_through.erase(body)

# Une Area3D ne bloque pas : on repousse le corps vers l'extérieur
func _block_body(body: Node3D) -> void:
	if body is CharacterBody3D:
		var dir := (body.global_transform.origin - global_transform.origin)
		dir.y = 0
		if dir.length() > 0.001:
			dir = dir.normalized()
		else:
			dir = Vector3.FORWARD
		body.global_transform.origin += dir * 0.05

func _on_timeout() -> void:
	explode()

func _get_level() -> Node:
	var levels := get_tree().get_nodes_in_group("level")
	if levels.size() > 0:
		return levels[0]
	return null

## Appelable de l'extérieur (réaction en chaîne)
func explode() -> void:
	if _has_exploded:
		return
	_has_exploded = true

	monitoring = false
	if collision:
		collision.disabled = true

	if owner_player and owner_player.has_method("on_bomb_exploded"):
		owner_player.on_bomb_exploded()

	var origin: Vector3 = global_transform.origin
	if _sliding:
		# Explose en plein vol : recale sur la grille
		origin.x = snappedf(origin.x, cell_size)
		origin.z = snappedf(origin.z, cell_size)
		_sliding = false
	var affected_positions: Array[Vector3] = []

	var level := _get_level()
	if level:
		# LevelBlocs gère les murs et casse les blocs
		var origin_cell: Vector2i = level.world_to_cell(origin)
		var cells: Array = level.explode(origin_cell, explosion_range)
		for c in cells:
			affected_positions.append(level.cell_to_world(c))
	else:
		# Secours : croix simple, sans détection de murs
		push_warning("Bomb: aucun node dans le groupe 'level', explosion de secours.")
		var directions: Array[Vector3] = [
			Vector3.ZERO,
			Vector3(1, 0, 0), Vector3(-1, 0, 0),
			Vector3(0, 0, 1), Vector3(0, 0, -1)
		]
		for dir in directions:
			for i in range(0, explosion_range + 1):
				if dir == Vector3.ZERO and i > 0:
					break
				affected_positions.append(origin + dir * cell_size * float(i))

	var unit: float = cell_size
	if level:
		unit = level.cell_size

	for pos in affected_positions:
		var cells_away: float = Vector2(origin.x, origin.z).distance_to(Vector2(pos.x, pos.z)) / unit
		_spawn_explosion_segment(pos, roundf(cells_away) * spread_delay_per_cell)

	# La position exacte de la bombe est incluse : son centre peut être décalé
	# par rapport au centre de la case de la grille
	var damage_positions := affected_positions.duplicate()
	damage_positions.append(origin)
	_apply_damage(damage_positions, unit)

	var tree := get_tree()
	if tree != null:
		queue_free()

func _spawn_explosion_segment(pos: Vector3, delay: float = 0.0) -> void:
	if explosion_effect_scene:
		var fx = explosion_effect_scene.instantiate()
		fx.start_delay = delay
		get_tree().current_scene.add_child(fx)
		fx.global_transform.origin = Vector3(pos.x, explosion_effect_height, pos.z)

# Blesse une seule fois chaque corps touché et déclenche les bombes voisines
func _apply_damage(positions: Array, unit: float) -> void:
	var world := get_world_3d()
	if world == null:
		return
	var space_state := world.direct_space_state

	# Boîte couvrant toute la case, à hauteur du joueur
	var shape := BoxShape3D.new()
	shape.size = Vector3(unit * 0.9, 1.0, unit * 0.9)

	var hit := {}
	for pos in positions:
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = shape
		params.transform = Transform3D(Basis(), Vector3(pos.x, global_position.y, pos.z))
		params.collide_with_areas = true
		params.collide_with_bodies = true
		params.exclude = [self]
		for result in space_state.intersect_shape(params, 16):
			hit[result.collider] = true

	for collider in hit.keys():
		if collider == self:
			continue
		if collider.has_method("take_damage"):
			collider.take_damage(damage)
		if collider.is_in_group("bombs") and collider.has_method("explode"):
			collider.explode()
