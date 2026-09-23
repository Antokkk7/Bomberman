extends CharacterBody3D

const SPEED = 5.0
const ACCELERATION = 8.0

@export var move_interval := 1.0   # délais de déplacement
@export var move_duration := 0.3   # pendant combien de temps il bouge à chaque tick

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D

var target: Node3D = null
var is_moving := false

func _ready() -> void:
	# On target le joueur via un groupe "joueur" (à voir quand on aura 2 joueurs)
	var joueurs = get_tree().get_nodes_in_group("joueur")
	if joueurs.size() > 0:
		target = joueurs[0]

	# Réglages
	nav_agent.path_desired_distance = 0.5
	nav_agent.target_desired_distance = 1.0
	
	# Timer qui déclenche un déplacement toutes les move_interval secondes
	var timer := Timer.new()
	timer.wait_time = move_interval
	timer.timeout.connect(_on_move_timer_timeout)
	add_child(timer)
	timer.start()

func _on_move_timer_timeout() -> void:
	is_moving = true
	await get_tree().create_timer(move_duration).timeout
	is_moving = false

func _physics_process(delta: float) -> void:
	velocity.y = 0

	if target == null or not is_moving:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
		move_and_slide()
		return

	nav_agent.target_position = target.global_position

	if nav_agent.is_navigation_finished():
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
		move_and_slide()
		return

	var next_path_pos: Vector3 = nav_agent.get_next_path_position()
	var direction: Vector3 = (next_path_pos - global_position)
	direction.y = 0
	direction = direction.normalized()

	var desired_velocity := direction * SPEED
	velocity.x = lerp(velocity.x, desired_velocity.x, ACCELERATION * delta)
	velocity.z = lerp(velocity.z, desired_velocity.z, ACCELERATION * delta)

	# Pour que le monstre regarde toujours dans la direction dans laquelle il va
	if direction.length() > 0.1:
		look_at(global_position + direction, Vector3.UP)

	move_and_slide()
