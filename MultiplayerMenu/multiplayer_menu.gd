extends Control

var player1_ready := false
var player2_ready := false


func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:

		# JOUEUR 1
		if event.keycode == KEY_Z:
			$Player1/Z.disabled = true

		elif event.keycode == KEY_Q:
			$Player1/Q.disabled = true

		elif event.keycode == KEY_S:
			$Player1/S.disabled = true

		elif event.keycode == KEY_D:
			$Player1/D.disabled = true
		
		elif event.keycode == KEY_A:
			$Player1/A.disabled = true

		# JOUEUR 2
		elif event.keycode == KEY_UP:
			$Player2/UpArrow.disabled = true

		elif event.keycode == KEY_LEFT:
			$Player2/LeftArrow.disabled = true

		elif event.keycode == KEY_DOWN:
			$Player2/DownArrow.disabled = true

		elif event.keycode == KEY_RIGHT:
			$Player2/RightArrow.disabled = true
			
		elif event.keycode == KEY_ENTER:
			$Player2/Enter.disabled = true


		# Vérifie si les joueurs ont validé toutes leurs touches
		check_ready()


func check_ready():
	if ($Player1/Z.disabled
	and $Player1/Q.disabled
	and $Player1/S.disabled
	and $Player1/D.disabled
	and $Player1/A.disabled):
		player1_ready = true

	if ($Player2/UpArrow.disabled
	and $Player2/LeftArrow.disabled
	and $Player2/DownArrow.disabled
	and $Player2/RightArrow.disabled
	and $Player2/Enter.disabled):
		player2_ready = true


	# Les deux joueurs sont prêts
	if player1_ready and player2_ready:
		get_tree().change_scene_to_file("res://ScenePrincipale/scenePrincipale.tscn")
