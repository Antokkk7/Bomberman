extends Control
class_name EndScreen

# ecran de fin de partie générique (victoire/defaite en sont juste des
# variantes avec des couleurs/textes differents, cf victory_screen.tscn
# et defeat_screen.tscn qui "héritent" de cette scene)

@export var title_text := "TITRE"
@export var title_color := Color(1, 1, 1)
@export var subtitle_text := ""
@export var button_text := "Retour au terrain"
@export_file("*.tscn") var terrain_scene_path := ""  # a remplir dans la scene qui hérite

@onready var _title: Label = $CenterContainer/Panel/Content/Title
@onready var _subtitle: Label = $CenterContainer/Panel/Content/Subtitle
@onready var _button: Button = $CenterContainer/Panel/Content/ReturnButton


func _ready() -> void:
	_title.text = title_text
	_title.add_theme_color_override("font_color", title_color)
	_subtitle.text = subtitle_text
	_subtitle.visible = subtitle_text != ""
	_button.text = button_text
	_button.pressed.connect(_on_button_pressed)
	_style_button()
	await get_tree().process_frame  # laisse le CenterContainer finir de calculer sa taille avant l'anim
	_animate_in()


# on recolore juste le bouton pour que ca matche le titre (vert pour victoire,
# rouge pour defaite), sans avoir a faire 2 boutons differents a la main
func _style_button() -> void:
	for state in ["normal", "hover", "pressed"]:
		var base := _button.get_theme_stylebox(state)
		if base == null or not (base is StyleBoxFlat):
			continue
		var box := (base as StyleBoxFlat).duplicate() as StyleBoxFlat
		box.border_color = title_color
		if state == "hover":
			box.bg_color = Color(title_color.r, title_color.g, title_color.b, 0.35)
		_button.add_theme_stylebox_override(state, box)


# petite anim d'entrée, sinon ca fait un peu sec quand l'ecran apparait direct
func _animate_in() -> void:
	modulate.a = 0.0
	var panel := $CenterContainer/Panel
	panel.scale = Vector2(0.85, 0.85)
	panel.pivot_offset = panel.size * 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.35)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.4)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_button_pressed() -> void:
	if terrain_scene_path != "":
		get_tree().change_scene_to_file("res://level/level_blocs.tscn")
