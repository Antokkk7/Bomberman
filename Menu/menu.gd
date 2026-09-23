extends Control

func _on_solo_button_pressed():
	get_tree().change_scene_to_file("res://ScenePrincipale/scenePrincipale.tscn")

func _on_multiplayer_button_pressed():
	get_tree().change_scene_to_file("res://MultiplayerMenu/multiplayerMenu.tscn")

func _on_quit_button_pressed():
	print("QUIT fonctionne !")
	get_tree().quit()
