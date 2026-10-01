extends Sprite3D

# Taille d'une case
@export var cell_size: float = 1.0
# Durée
@export var duration: float = 0.6
# Délai 
var start_delay: float = 0.0

# Taille du spreadsheet (c'était 173x193) je crois
const largeur := 173.0

func _ready() -> void:
	pixel_size = cell_size / largeur
	frame = 0
	visible = start_delay <= 0.0

	var tween := create_tween()
	if start_delay > 0.0:
		tween.tween_interval(start_delay)
		tween.tween_callback(show)
	tween.tween_property(self, "frame", hframes * vframes - 1, duration)
	tween.finished.connect(queue_free)
