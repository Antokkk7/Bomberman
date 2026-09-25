extends CharacterBody3D
class_name Player

## Script du joueur pour un Bomberman 3D en vue isométrique fixe.
## Déplacement case par case sur une grille, avec interpolation fluide.
##
## Structure de scène attendue :
## Player (CharacterBody3D, ce script)
## ├── MeshInstance3D (le modèle du personnage)
## └── CollisionShape3D

## Taille d'une case de la grille (doit être identique à celle de Bomb.gd)
@export var cell_size: float = 2.0
## Durée du déplacement d'une case à l'autre (secondes)
@export var move_duration: float = 0.15
## Scène de la bombe à instancier
@export var bomb_scene: PackedScene
## Nombre de bombes que le joueur peut poser en même temps
@export var max_bombs: int = 1
## Référence à la caméra isométrique fixe (optionnel).
## Si assignée, les directions "haut/bas/gauche/droite" sont recalculées
## selon l'angle de vue de la caméra pour rester intuitives à l'écran.
@export var camera_path: NodePath

var _camera: Camera3D = null
var _is_moving: bool = false
var _target_position: Vector3
var _bombs_available: int
# Direction "avant" et "droite" du joueur projetées sur le sol (Y = 0),
# recalculées une fois au démarrage à partir de la caméra si fournie.
var _dir_forward: Vector3 = Vector3.FORWARD
var _dir_right: Vector3 = Vector3.RIGHT

func _ready() -> void:
	_bombs_available = max_bombs

	if camera_path != NodePath(""):
		_camera = get_node(camera_path) as Camera3D

	if _camera:
		_dir_forward = -_camera.global_transform.basis.z
		_dir_right = _camera.global_transform.basis.x
	# On aligne ces directions sur les 4 axes de la grille les plus proches
	_dir_forward = _snap_to_grid_axis(_dir_forward)
	_dir_right = _snap_to_grid_axis(_dir_right)

	# Aligner la position de départ sur la grille
	global_transform.origin = _snap_position_to_grid(global_transform.origin)
	_target_position = global_transform.origin

## Ramène un vecteur (X/Z) à l'axe de grille le plus proche parmi
## (1,0,0), (-1,0,0), (0,0,1), (0,0,-1)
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

func _physics_process(delta: float) -> void:
	if _is_moving:
		_process_movement_tween(delta)
	else:
		_process_input()

func _process_input() -> void:
	var input_dir := Vector3.ZERO

	if Input.is_action_pressed("move_up"):
		input_dir = _dir_forward
	elif Input.is_action_pressed("move_down"):
		input_dir = -_dir_forward
	elif Input.is_action_pressed("move_left"):
		input_dir = -_dir_right
	elif Input.is_action_pressed("move_right"):
		input_dir = _dir_right

	if input_dir != Vector3.ZERO:
		_try_move(input_dir)

	if Input.is_action_just_pressed("place_bomb"):
		_place_bomb()

## Tente de déplacer le joueur d'une case dans la direction donnée,
## seulement si la case de destination est libre.
func _try_move(direction: Vector3) -> void:
	var destination := global_transform.origin + direction * cell_size

	if _is_cell_blocked(destination):
		# On tourne quand même le personnage vers la direction visée,
		# même s'il ne peut pas avancer.
		_face_direction(direction)
		return

	_face_direction(direction)
	_target_position = destination
	_is_moving = true

func _face_direction(direction: Vector3) -> void:
	if direction.length() > 0.001:
		look_at(global_transform.origin + direction, Vector3.UP)

## Vérifie si la case visée contient un mur ou une bombe.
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
		if collider.is_in_group("solid_walls") \
				or collider.is_in_group("destructible_walls") \
				or collider.is_in_group("bombs"):
			return true
	return false

## Avance en douceur vers la case cible (interpolation linéaire).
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
		push_warning("Player: bomb_scene n'est pas assignée dans l'inspecteur.")
		return

	var cell_pos := _snap_position_to_grid(global_transform.origin)

	var bomb = bomb_scene.instantiate()
	get_tree().current_scene.add_child(bomb)
	bomb.global_transform.origin = cell_pos
	bomb.owner_player = self

	_bombs_available -= 1

## Appelée par la bombe (Bomb.gd) quand elle explose, pour rendre
## le stock de bombes disponible au joueur.
func on_bomb_exploded() -> void:
	_bombs_available = min(_bombs_available + 1, max_bombs)

## Appelable depuis l'extérieur (ex: si le joueur est touché par une explosion)
func take_damage(amount: int) -> void:
	# À adapter selon votre système de vie / game over
	print("Le joueur a pris ", amount, " dégât(s).")
