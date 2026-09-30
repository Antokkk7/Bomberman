extends CharacterBody3D
class_name Monstre

signal died

## Délai avant de commencer à avancer (pendant l'anim de marche)
@export var windup := 1.0
## Durée du déplacement d'une case
@export var move_duration := 0.6
## Pause entre deux déplacements
@export var rest := 2.0
## Dégâts infligés au joueur au contact
@export var damage := 1
## Délai pendant lequel le joueur ne peut plus être blessé par un monstre
@export var damage_cooldown := 5.0

# partagé entre tous les monstres
static var _next_damage_ms := 0

var level: LevelBlocs = null
var cell := Vector2i.ZERO
var target_cell := Vector2i.ZERO

var _anim: AnimationPlayer = null
var _current_anim := ""
var _wanted_anim := ""
var _attacking := false
var _dead := false

@onready var _hit_area: Area3D = $HitArea


func _ready() -> void:
	_setup_animations()
	_hit_area.body_entered.connect(_on_hit_area_body_entered)
	_behavior_loop()


func _behavior_loop() -> void:
	# attend que LevelBlocs ait placé le monstre
	await get_tree().process_frame
	if not is_inside_tree():
		return

	level = get_tree().get_first_node_in_group("level") as LevelBlocs
	if level == null:
		push_warning("Monstre: aucun LevelBlocs trouvé")
		return

	cell = level.world_to_cell(global_position)
	target_cell = cell
	global_position = _cell_position(cell)

	while is_inside_tree() and not _dead:
		var dir := _pick_direction()
		if dir == Vector2i.ZERO:
			await get_tree().create_timer(rest).timeout
			continue

		# la case visée est réservée pour les autres monstres
		target_cell = cell + dir
		var target_pos := _cell_position(target_cell)

		look_at(global_position + Vector3(dir.x, 0.0, dir.y), Vector3.UP)

		_play_anim("glorpWalk", true)
		await get_tree().create_timer(windup).timeout
		if not is_inside_tree() or _dead:
			return

		var tw := create_tween()
		tw.tween_property(self, "global_position", target_pos, move_duration)
		await tw.finished
		if not is_inside_tree() or _dead:
			return
		cell = target_cell

		_play_anim("glorpIdle")
		await get_tree().create_timer(rest).timeout


func _pick_direction() -> Vector2i:
	var free: Array[Vector2i] = []
	for dir in LevelBlocs.DIRECTIONS:
		if _is_cell_free(cell + dir):
			free.append(dir)
	if free.is_empty():
		return Vector2i.ZERO
	return free.pick_random()


func _is_cell_free(c: Vector2i) -> bool:
	if not level.is_walkable(c):
		return false
	for bomb in get_tree().get_nodes_in_group("bombs"):
		if bomb is Node3D and level.world_to_cell(bomb.global_position) == c:
			return false
	for other in get_tree().get_nodes_in_group("monstre"):
		if other == self or not other is Monstre:
			continue
		if other.cell == c or other.target_cell == c:
			return false
	return true


func _cell_position(c: Vector2i) -> Vector3:
	var p := level.cell_to_world(c)
	p.y = global_position.y
	return p


# --- animations ---

func _setup_animations() -> void:
	_anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		push_warning("Monstre: aucun AnimationPlayer trouvé")
		return
	_anim.get_animation("glorpIdle").loop_mode = Animation.LOOP_LINEAR
	_anim.get_animation("glorpWalk").loop_mode = Animation.LOOP_NONE
	_anim.animation_finished.connect(_on_animation_finished)
	_play_anim("glorpIdle")


func _play_anim(anim_name: String, restart := false) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	_wanted_anim = anim_name
	if _attacking:
		return  # cycle
	if _current_anim == anim_name and not restart:
		return
	_current_anim = anim_name
	_anim.play(anim_name, 0.15)


func attack() -> void:
	if _attacking or _anim == null or not _anim.has_animation("glorpAtak"):
		return
	_attacking = true
	_current_anim = "glorpAtak"
	_anim.play("glorpAtak", 0.1)


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name != &"glorpAtak":
		return
	_attacking = false
	if _dead:
		return
	# le joueur est toujours au contact : il réattaque même si 0 dmg avec les frames d'invincibiltié
	for body in _hit_area.get_overlapping_bodies():
		if body is Player:
			_hit_player(body)
			return
	_current_anim = ""
	_play_anim(_wanted_anim if _wanted_anim != "" else "glorpIdle")


# --- combat ---

func _on_hit_area_body_entered(body: Node3D) -> void:
	if body is Player:
		_hit_player(body)


func _hit_player(player: Player) -> void:
	if _dead:
		return
	attack()
	var now := Time.get_ticks_msec()
	if now >= _next_damage_ms:
		_next_damage_ms = now + int(damage_cooldown * 1000.0)
		player.take_damage(damage)


# appelée par la bombe
func take_damage(_amount: int) -> void:
	if _dead:
		return
	_dead = true
	died.emit()
	remove_from_group("monstre")
	_hit_area.set_deferred("monitoring", false)
	$CollisionShape3D.set_deferred("disabled", true)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.25)
	tw.tween_callback(queue_free)
