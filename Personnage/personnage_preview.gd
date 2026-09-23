extends CharacterBody2D

@onready var anim_player: AnimationPlayer = $Sprite2D/AnimationPlayer

func _ready() -> void:
	anim_player.play("BomberBombePreview")

func _physics_process(_delta: float) -> void:
	velocity = Vector2.ZERO
	move_and_slide()
