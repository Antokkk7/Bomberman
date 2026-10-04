extends CharacterBody3D
class_name Player

## Doit correspondre à la grille
@export var cell_size: float = 0.5
## Durée d'un déplacement
@export var move_duration: float = 0.08
@export var bomb_scene: PackedScene
@export var max_bombs: int = 1
## Caméra pour orienter les directions (optionnel)
@export var camera_path: NodePath
@export var PV: Control
## Point de respawn (optionnel)
@export var spawn_point_path: NodePath
@export var invincibility_duration: float = 1.5
## Délai mort -> écran de défaite
@export var defeat_delay: float = 1.0
@export var player_id: int = 1

var _camera: Camera3D = null
var _anim: AnimationPlayer = null
var _current_anim: String = ""
var _action_anim_playing: bool = false
var _is_moving: bool = false
var _invincible_until_ms: int = 0
var _target_position: Vector3
var _bombs_available: int
var _spawn_position: Vector3
var _dir_forward: Vector3 = Vector3.FORWARD
var _dir_right: Vector3 = Vector3.RIGHT

var pv: int = 3
var _bomb_range_bonus: int = 0
var _is_dead: bool = false
var _is_won: bool = false

func _ready() -> void:
	_bombs_available = max_bombs
	_setup_animations()

	if camera_path != NodePath(""):
		_camera = get_node(camera_path) as Camera3D

	if _camera:
		_dir_forward = -_camera.global_transform.basis.z
		_dir_right = _camera.global_transform.basis.x
	_dir_forward = _snap_to_grid_axis(_dir_forward)
	_dir_right = _snap_to_grid_axis(_dir_right)

	global_transform.origin = _snap_position_to_grid(global_transform.origin)
	_target_position = global_transform.origin

	if spawn_point_path != NodePath(""):
		var spawn_node := get_node(spawn_point_path) as Node3D
		if spawn_node:
			_spawn_position = _snap_position_to_grid(spawn_node.global_transform.origin)
		else:
			_spawn_position = global_transform.origin
	else:
		_spawn_position = global_transform.origin

	# Protection dès l'apparition
	_grant_invincibility(invincibility_duration)

# Ramène sur l'axe de grille le plus proche
func _snap_to_grid_axis(v: Vector3) -> Vector3:
	v.y = 0
	if abs(v.x) >= abs(v.z):
		return Vector3(sign(v.x), 0, 0)
	else:
		return Vector3(0, 0, sign(v.z))

func _snap_position_to_grid(pos: Vector3) -> Vector3:
	return Vector3(
		round(pos.x / cell_size) * cell_size,
		pos.y,
		round(pos.z / cell_size) * cell_size
	)

func set_spawn_position(pos: Vector3) -> void:
	var snapped_pos := _snap_position_to_grid(pos)
	global_position = snapped_pos
	_target_position = snapped_pos
	_spawn_position = snapped_pos
	_grant_invincibility(invincibility_duration)

# Prolonge l'invincibilité sans jamais la raccourcir
func _grant_invincibility(duration: float) -> void:
	_invincible_until_ms = maxi(_invincible_until_ms, Time.get_ticks_msec() + int(duration * 1000.0))

func _is_currently_invincible() -> bool:
	return Time.get_ticks_msec() < _invincible_until_ms

func _physics_process(delta: float) -> void:
	if _is_won:
		return
	if _is_moving:
		_process_movement_tween(delta)
	else:
		_process_input()
	_update_animation()

func _setup_animations() -> void:
	_anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		return
	for anim_name in ["Idle", "Walk"]:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_anim.animation_finished.connect(_on_animation_finished)
	_play_anim("Idle")

func _play_anim(anim_name: String) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	if _current_anim == anim_name:
		return
	_current_anim = anim_name
	_anim.play(anim_name, 0.1)

# Animation ponctuelle prioritaire sur Idle/Walk
func _play_action_anim(anim_name: String) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	_action_anim_playing = true
	_current_anim = anim_name
	_anim.play(anim_name, 0.05)

func _on_animation_finished(anim_name: StringName) -> void:
	if _action_anim_playing and String(anim_name) == _current_anim:
		_action_anim_playing = false
		_current_anim = ""

func _update_animation() -> void:
	if _action_anim_playing:
		return

	var wants_move := _is_moving

	if player_id == 1:
		wants_move = wants_move \
			or Input.is_action_pressed("move_up") \
			or Input.is_action_pressed("move_down") \
			or Input.is_action_pressed("move_left") \
			or Input.is_action_pressed("move_right")

	elif player_id == 2:
		wants_move = wants_move \
			or Input.is_action_pressed("P2_up") \
			or Input.is_action_pressed("P2_down") \
			or Input.is_action_pressed("P2_left") \
			or Input.is_action_pressed("P2_right")

	_play_anim("Walk" if wants_move else "Idle")

func _process_input() -> void:
	var input_dir := Vector3.ZERO

	if player_id == 1:
		# JOUEUR 1
		if Input.is_action_pressed("move_up"):
			input_dir = _dir_forward
		elif Input.is_action_pressed("move_down"):
			input_dir = -_dir_forward
		elif Input.is_action_pressed("move_left"):
			input_dir = -_dir_right
		elif Input.is_action_pressed("move_right"):
			input_dir = _dir_right

		if Input.is_action_just_pressed("place_bomb"):
			_place_bomb()

		if Input.is_action_just_pressed("kick_bomb"):
			_kick_bomb()

	elif player_id == 2:
		# JOUEUR 2
		if Input.is_action_pressed("P2_up"):
			input_dir = _dir_forward
		elif Input.is_action_pressed("P2_down"):
			input_dir = -_dir_forward
		elif Input.is_action_pressed("P2_left"):
			input_dir = -_dir_right
		elif Input.is_action_pressed("P2_right"):
			input_dir = _dir_right

		if Input.is_action_just_pressed("P2_atk"):
			_place_bomb()

		if Input.is_action_just_pressed("P2_kick"):
			_kick_bomb()

	if input_dir != Vector3.ZERO:
		_try_move(input_dir)

func _try_move(direction: Vector3) -> void:
	var destination := global_transform.origin + direction * cell_size

	# Se tourne même sans pouvoir avancer
	_face_direction(direction)
	if _is_cell_blocked(destination):
		return

	_target_position = destination
	_is_moving = true

func _face_direction(direction: Vector3) -> void:
	if direction.length() > 0.001:
		# Le modèle regarde vers +Z
		look_at(global_transform.origin - direction, Vector3.UP)

# Obstacle sur la case visée
func _is_cell_blocked(destination: Vector3) -> bool:
	var space_state := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = cell_size * 0.3
	params.shape = shape
	params.transform = Transform3D(Basis(), destination)
	params.collide_with_areas = true
	params.collide_with_bodies = true
	params.exclude = [self]

	var results := space_state.intersect_shape(params, 8)
	for result in results:
		var collider = result.collider
		if collider.is_in_group("solid_wall") \
				or collider.is_in_group("destructible_block") \
				or collider.is_in_group("bombs"):
			return true
	return false

func _process_movement_tween(delta: float) -> void:
	var current := global_transform.origin
	var new_pos := current.move_toward(_target_position, (cell_size / move_duration) * delta)
	global_transform.origin = new_pos

	if new_pos.distance_to(_target_position) < 0.01:
		global_transform.origin = _target_position
		_is_moving = false

func _place_bomb() -> void:
	if _bombs_available <= 0:
		return
	if bomb_scene == null:
		push_warning("Player: bomb_scene n'est pas assignée.")
		return

	var forward := global_transform.basis.z
	forward.y = 0.0
	forward = _snap_to_grid_axis(forward)

	var cell_pos := _snap_position_to_grid(global_transform.origin + forward * cell_size)
	if _is_cell_blocked(cell_pos):
		return

	var bomb = bomb_scene.instantiate()
	get_tree().current_scene.add_child(bomb)
	bomb.global_transform.origin = cell_pos
	bomb.owner_player = self
	bomb.explosion_range += _bomb_range_bonus

	_bombs_available -= 1
	_play_action_anim("PoserBombe")

# Envoie la bombe devant le personnage
func _kick_bomb() -> void:
	var forward := global_transform.basis.z
	forward.y = 0.0
	forward = _snap_to_grid_axis(forward)

	var params := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = cell_size * 0.4
	params.shape = shape
	var front := global_transform.origin + forward * cell_size
	params.transform = Transform3D(Basis(), front + Vector3.UP * 0.5)
	params.collide_with_areas = true
	params.collide_with_bodies = false
	params.exclude = [self]

	for result in get_world_3d().direct_space_state.intersect_shape(params, 8):
		var c = result.collider
		if c.is_in_group("bombs") and c.has_method("kick"):
			c.kick(forward)
			return

# Appelée par la bombe : rend le stock
func on_bomb_exploded() -> void:
	_bombs_available = min(_bombs_available + 1, max_bombs)

func increase_bomb_range() -> void:
	_bomb_range_bonus += 1

func add_extra_bomb() -> void:
	max_bombs += 1
	_bombs_available += 1

func take_damage(amount: int) -> void:
	if _is_currently_invincible() or _is_dead or _is_won:
		return

	pv = max(pv - amount, 0)

	if PV:
		PV.update_hearts(pv)

	if pv > 0:
		_play_action_anim("Damage")
		respawn()
	else:
		_is_dead = true
		_play_action_anim("GameOver")
		await get_tree().create_timer(defeat_delay).timeout
		if is_inside_tree():
			get_tree().change_scene_to_file("res://ui/defeat_screen.tscn")

func is_dead() -> bool:
	return _is_dead

func start_victory() -> void:
	_is_won = true
	_is_moving = false
	_play_action_anim("Victory")

func respawn() -> void:
	_is_moving = false
	global_transform.origin = _spawn_position
	_target_position = _spawn_position
	_grant_invincibility(invincibility_duration)

# Remplace la texture de ce joueur uniquement (les matériaux sont dupliqués,
# donc le joueur 1 n'est pas affecté)
func apply_skin(texture: Texture2D) -> void:
	if texture == null:
		return
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for i in mesh_instance.mesh.get_surface_count():
			var base_mat := mesh_instance.get_active_material(i) as BaseMaterial3D
			if base_mat == null:
				continue
			var mat := base_mat.duplicate() as BaseMaterial3D
			mat.albedo_texture = texture
			mesh_instance.set_surface_override_material(i, mat)
