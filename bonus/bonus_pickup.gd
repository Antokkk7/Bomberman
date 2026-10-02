class_name BonusPickup
extends Area3D

enum Type { RANGE, EXTRA_BOMB }

var type: Type = Type.RANGE

func _ready() -> void:
	var color := Color(1.0, 0.45, 0.1) if type == Type.RANGE else Color(0.2, 0.6, 1.0)
	var text := "+1 portée" if type == Type.RANGE else "+1 bombe"

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.4
	col.shape = shape
	col.position.y = 0.4
	add_child(col)

	var visual := Node3D.new()
	add_child(visual)

	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.25
	sphere.height = 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	sphere.material = mat
	mesh.mesh = sphere
	mesh.position.y = 0.4
	visual.add_child(mesh)

	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 0.85
	visual.add_child(label)

	var tween := create_tween().set_loops()
	tween.tween_property(visual, "position:y", 0.12, 0.6).set_trans(Tween.TRANS_SINE)
	tween.tween_property(visual, "position:y", 0.0, 0.6).set_trans(Tween.TRANS_SINE)

	monitorable = false
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	var player := body as Player
	if player == null:
		return
	match type:
		Type.RANGE:
			player.increase_bomb_range()
		Type.EXTRA_BOMB:
			player.add_extra_bomb()
	queue_free()
