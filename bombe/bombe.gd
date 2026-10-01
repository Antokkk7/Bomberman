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
##
## L'explosion et la destruction des murs cassables passent par la grille
## logique de LevelBlocs (recherché via le groupe "level"), pas par des
## requêtes physiques directes sur les murs.

## Temps avant explosion (secondes)
@export var fuse_time: float = 3.0
## Portée de l'explosion (nombre de cases dans chaque direction)
@export var explosion_range: int = 2
## Taille d'une case de la grille (utilisée seulement en secours si aucun
## LevelBlocs n'est trouvé dans la scène - sinon on prend son cell_size)
@export var cell_size: float = 0.5
## Dégâts infligés
@export var damage: int = 1
## Scène de l'effet d'explosion (optionnel)
@export var explosion_effect_scene: PackedScene = preload("res://bombe/explosion_fx.tscn")
## Hauteur à laquelle on affiche le feu
@export var explosion_effect_height: float = 1.0
## Délai entre deux cases successives 
@export var spread_delay_per_cell: float = 0.1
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

	# La bombe est placée au niveau des "pieds" du joueur (y=0 dans son
	# repère) ; on la remonte de son propre rayon pour qu'elle repose sur
	# le sol au lieu d'être à moitié enfoncée dedans.
	if collision and collision.shape is SphereShape3D:
		var r: float = (collision.shape as SphereShape3D).radius
		global_transform.origin.y += r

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

## Cherche le node LevelBlocs de la scène (groupe "level").
func _get_level() -> Node:
	var levels := get_tree().get_nodes_in_group("level")
	if levels.size() > 0:
		return levels[0]
	return null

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
	var affected_positions: Array[Vector3] = []

	var level := _get_level()
	if level:
		# On passe par la grille logique de LevelBlocs : elle sait déjà
		# où sont les murs, s'arrête dessus, et casse les blocs cassables
		# (destroy_block) correctement - on ne devine plus rien nous-mêmes.
		var origin_cell: Vector2i = level.world_to_cell(origin)
		var cells: Array = level.explode(origin_cell, explosion_range)
		for c in cells:
			affected_positions.append(level.cell_to_world(c))
	else:
		# Secours si aucun LevelBlocs trouvé : explosion en croix classique
		# sans détection de murs (mieux que rien, mais moins précis).
		push_warning("Bomb: aucun node dans le groupe 'level' trouvé, explosion en secours sans destruction de murs.")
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

	# Distance pour calc le nbr de cases entre la bombe et chaque flamme
	var unit: float = cell_size
	if level:
		unit = level.cell_size

	for pos in affected_positions:
		var cells_away: float = Vector2(origin.x, origin.z).distance_to(Vector2(pos.x, pos.z)) / unit
		_spawn_explosion_segment(pos, roundf(cells_away) * spread_delay_per_cell)

	#await get_tree().create_timer(0.5).timeout
	var tree := get_tree()

	if tree != null:
		
		queue_free()

## Fait apparaître un segment d'explosion à une position donnée et
## applique les dégâts / déclenche les bombes voisines (chaîne).
## La destruction des murs est déjà gérée par LevelBlocs.explode() ;
## ici on ne s'occupe que des corps physiques (joueurs, autres bombes).
func _spawn_explosion_segment(pos: Vector3, delay: float = 0.0) -> void:
	if explosion_effect_scene:
		var fx = explosion_effect_scene.instantiate()
		fx.start_delay = delay
		get_tree().current_scene.add_child(fx)
		fx.global_transform.origin = Vector3(pos.x, explosion_effect_height, pos.z)

	#var space_state := get_world_3d().direct_space_state
	var world := get_world_3d()
	if world == null:
		return
		
	var space_state := world.direct_space_state

	var params := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = cell_size * 0.4
	params.shape = shape
	params.transform = Transform3D(Basis(), pos)
	params.collide_with_areas = true
	params.collide_with_bodies = true
	params.exclude = [self]

	var results := space_state.intersect_shape(params, 16)

	for result in results:
		var collider = result.collider
		if collider == self:
			continue

		if collider.has_method("take_damage"):
			collider.take_damage(damage)

		if collider.is_in_group("bombs") and collider.has_method("explode"):
			collider.explode()
