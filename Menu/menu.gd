extends Control

@onready var title: Label = $VBox/TitleLabel
@onready var solo_button: Button = $VBox/SoloButton

func _ready():
	solo_button.grab_focus()
	
	# Regardez cette masterclass
	await get_tree().process_frame
	title.pivot_offset = title.size / 2.0
	var tween := create_tween().set_loops()
	tween.tween_property(title, "scale", Vector2(1.05, 1.05), 0.8).set_trans(Tween.TRANS_SINE)
	tween.tween_property(title, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)

func _on_solo_button_pressed():
	GameMode.is_multiplayer = false
	get_tree().change_scene_to_file("res://level/level_blocs.tscn")

func _on_multiplayer_button_pressed():
	GameMode.is_multiplayer = true
	get_tree().change_scene_to_file("res://MultiplayerMenu/multiplayerMenu.tscn")

func _on_quit_button_pressed():
	get_tree().quit()
