class_name Health
extends Control

signal game_over

const coeur: Texture2D = preload("res://images/heart pixel art 32x32.png")
const coeurDMG: Texture2D = preload("res://images/brokenheart pixel art 32x32.png")

@export var player_label := "J1"

@onready var label: Label = $Label
@onready var heart1: TextureRect = $HBoxContainer/Heart
@onready var heart2: TextureRect = $HBoxContainer/Heart2
@onready var heart3: TextureRect = $HBoxContainer/Heart3

func _ready() -> void:
	add_to_group("PV")
	label.text = player_label
	update_hearts(3)

func update_hearts(hp: int) -> void:
	
	heart1.texture = coeur if hp > 0 else coeurDMG
	heart2.texture = coeur if hp > 1 else coeurDMG
	heart3.texture = coeur if hp > 2 else coeurDMG

	if hp <= 0:
		game_over.emit()
