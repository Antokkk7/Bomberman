extends Control
class_name EndScreen

# ecran de fin de partie générique (victoire/defaite en sont juste des
# variantes avec des couleurs/textes differents, cf victory_screen.tscn
# et defeat_screen.tscn qui "héritent" de cette scene)
#
# pas d'animation d'apparition ici expres: ca compliquait le timing pour
# rien (et ca posait souci a l'export HTML sur itch), le panneau s'affiche
# direct, c'est plus simple et ca marche partout pareil

@export var title_text := "TITRE"
@export var title_color := Color(1, 1, 1)
@export var subtitle_text := ""
@export var button_text := "Retour au terrain"
@export_file("*.tscn") var terrain_scene_path := ""  # a remplir dans la scene qui hérite

@onready var _title: Label = $CenterContainer/Panel/Content/Title
@onready var _subtitle: Label = $CenterContainer/Panel/Content/Subtitle
@onready var _button: Button = $CenterContainer/Panel/Content/ReturnButton


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_to_viewport)
	_title.text = title_text
	_title.add_theme_color_override("font_color", title_color)
	_subtitle.text = subtitle_text
	_subtitle.visible = subtitle_text != ""
	_button.text = button_text
	_button.pressed.connect(_on_button_pressed)
	_style_button()
	_fit_to_viewport()
	await get_tree().process_frame
	_fit_to_viewport()


# Fix sur le viewport du W/L screen (pitié fonctionne)
func _fit_to_viewport() -> void:
	var s := get_viewport_rect().size
	for c in [self, $Bg, $CenterContainer]:
		c.set_anchors_preset(Control.PRESET_TOP_LEFT)
		c.position = Vector2.ZERO
		c.size = s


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


func _on_button_pressed() -> void:
	if terrain_scene_path != "":
		get_tree().change_scene_to_file("res://Menu/menu.tscn")
