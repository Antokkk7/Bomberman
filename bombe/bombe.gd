extends Area3D
class_name Bomb

## Script de bombe pour un Bomberman en 3D, basé sur Area3D.
## À attacher à la racine (Area3D) de la scène "Bomb.tscn".
##
## Structure de scène attendue :
## Bomb (Area3D, ce script)
## ├── MeshInstance3D (le modèle de la bombe)
## ├── CollisionShape3D (forme = 1 case de la grille, sert à détecter
## │                      le joueur qui marche dessus / en sort)
## └── bomb_timer (Timer)
##
## Important : le joueur doit être un "body" physique (CharacterBody3D
## par ex.) avec sa collision sur une couche que cette Area3D "monitor".

## Temps avant explosion (secondes)
@export var fuse_time: float = 3.0
## Portée de l'explosion (nombre de cases dans chaque direction)
@export var explosion_range: int = 2
## Taille d'une case de la grille (doit correspondre à votre niveau)
@export var cell_size: float = 2.0
## Dégâts infligés
@export var damage: int = 1
## Scène de l'effet d'explosion (optionnel)
@export var explosion_effect_scene: PackedScene
## Le joueur qui a posé la bombe (pour lui rendre son stock de bombes)
var owner_player: Node = null

@onready var timer: Timer = $bomb_timer
@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var collision: CollisionShape3D = $CollisionShape3D

var _has_exploded: bool = false
# Corps actuellement "excusés" de la collision (le joueur qui vient de poser
# la bombe, tant qu'il n'a pas quitté la case au moins une fois)
var _bodies_allowed_through: Array = []

func _ready() -> void:
	add_to_group("bombs")

	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	# Le joueur qui vient de poser la bombe peut sortir de sa case
	# librement, tant qu'il n'y est pas déjà.
	if owner_player:
		_bodies_allowed_through.append(owner_player)

	timer.wait_time = fuse_time
	timer.one_shot = true
	timer.timeout.connect(_on_timeout)
	timer.start()

	_pulse_animation()

func _pulse_animation() -> void:
	if mesh == null:
		return
	var tween := create_tween()
	tween.set_loops()
	tween.tween_property(mesh, "scale", Vector3(1.15, 1.15, 1.15), 0.3)
	tween.tween_property(mesh, "scale", Vector3(1.0, 1.0, 1.0), 0.3)

## Gère le "blocage" : un corps qui entre est repoussé/bloqué,
## sauf s'il fait partie de la liste des corps autorisés (celui qui
## vient de poser la bombe, tant qu'il n'est pas ressorti).
func _on_body_entered(body: Node3D) -> void:
	if _has_exploded:
		return
	if body in _bodies_allowed_through:
		return
	_block_body(body)

func _on_body_exited(body: Node3D) -> void:
	# Dès que le poseur est sorti de la case une fois, la bombe redevient
	# solide pour lui aussi (comportement classique Bomberman).
	if body in _bodies_allowed_through:
		_bodies_allowed_through.erase(body)

## Empêche le corps d'avancer dans la case de la bombe.
## Comme une Area3D ne bloque pas physiquement, on repousse le corps
## à l'extérieur en annulant son déplacement.
func _block_body(body: Node3D) -> void:
	if body is CharacterBody3D:
		var dir := (body.global_transform.origin - global_transform.origin)
		dir.y = 0
		if dir.length() > 0.001:
			dir = dir.normalized()
		else:
			dir = Vector3.FORWARD
		body.global_transform.origin += dir * 0.05
		# Alternative plus propre : gérer le blocage directement dans le
		# script du joueur avec get_overlapping_bodies() avant de bouger.

func _on_timeout() -> void:
	explode()

## Déclenche l'explosion (appelable aussi de l'extérieur pour la réaction en chaîne)
func explode() -> void:
	if _has_exploded:
		return
	_has_exploded = true

	# Plus personne n'est bloqué une fois que ça explose
	monitoring = false
	if collision:
		collision.disabled = true

	if owner_player and owner_player.has_method("on_bomb_exploded"):
		owner_player.on_bomb_exploded()

	var origin: Vector3 = global_transform.origin
	var directions: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(1, 0, 0), Vector3(-1, 0, 0),
		Vector3(0, 0, 1), Vector3(0, 0, -1)
	]

	for dir in directions:
		for i in range(0, explosion_range + 1):
			if dir == Vector3.ZERO and i > 0:
				break
			var offset := dir * cell_size * float(i)
			var pos := origin + offset
			var blocked := _spawn_explosion_segment(pos)
			if blocked and i > 0:
				break

	await get_tree().create_timer(0.5).timeout
	queue_free()

## Fait apparaître un segment d'explosion à une position donnée,
## applique les dégâts et déclenche les bombes voisines.
## Retourne true si un obstacle bloque la propagation.
func _spawn_explosion_segment(pos: Vector3) -> bool:
	if explosion_effect_scene:
		var fx = explosion_effect_scene.instantiate()
		get_tree().current_scene.add_child(fx)
		fx.global_transform.origin = pos

	var space_state := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = cell_size * 0.4
	params.shape = shape
	params.transform = Transform3D(Basis(), pos)
	params.collide_with_areas = true
	params.collide_with_bodies = true
	params.exclude = [self]

	var results := space_state.intersect_shape(params, 16)
	var blocked_here := false

	for result in results:
		var collider = result.collider
		if collider == self:
			continue

		if collider.has_method("take_damage"):
			collider.take_damage(damage)

		if collider.is_in_group("bombs") and collider.has_method("explode"):
			collider.explode()

		if collider.is_in_group("destructible_walls"):
			if collider.has_method("destroy"):
				collider.destroy()
			blocked_here = true

		if collider.is_in_group("solid_walls"):
			blocked_here = true

	return blocked_here
