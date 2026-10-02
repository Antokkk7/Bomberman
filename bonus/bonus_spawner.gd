class_name BonusSpawner
extends Node

# 5% chance de drop sur les briques
@export var drop_chance: float = 0.05

var _already_dropped: Array = []

func _ready() -> void:
	get_parent().block_destroyed.connect(_on_block_destroyed)

func _on_block_destroyed(_cell: Vector2i, world_position: Vector3) -> void:
	var remaining: Array = []
	for t in BonusPickup.Type.values():
		if not t in _already_dropped:
			remaining.append(t)
	if remaining.is_empty() or randf() >= drop_chance:
		return

	var chosen = remaining.pick_random()
	_already_dropped.append(chosen)

	var pickup := BonusPickup.new()
	pickup.type = chosen
	get_parent().add_child(pickup)
	pickup.global_position = world_position
