extends CharacterBody2D

@onready var anim_etoile: AnimationPlayer = $Sprite2D/AnimationPlayer

func _ready() -> void:
	anim_etoile.play("EtoilePreview")

func _physics_process(_delta: float) -> void:
	velocity = Vector2.ZERO
	move_and_slide()
