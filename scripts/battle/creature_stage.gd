extends SubViewportContainer
class_name CreatureStage
## A small 3D stage that shows one creature's model in the battle UI. Has its
## own world (so the paused overworld isn't rendered) with a camera framed to
## the model's size, a light, and a soft ground shadow.

@export var yaw_degrees: float = 0.0  ## turn the model; 0 = facing the camera

const FILL: float = 1.35  ## frame height as a multiple of the model's height

var _model: CreatureModel

@onready var _camera: Camera3D = $SubViewport/Camera3D
@onready var _pivot: Node3D = $SubViewport/Pivot
@onready var _shadow: MeshInstance3D = $SubViewport/Shadow


func show_creature(data: Creature) -> void:
	if _model != null:
		_model.queue_free()
		_model = null
	if data == null or data.model_scene == null:
		return
	_model = data.model_scene.instantiate() as CreatureModel
	_pivot.add_child(_model)
	_pivot.rotation_degrees.y = yaw_degrees
	_frame(_model.height, _model.radius)


func play_attack() -> void:
	if _model != null:
		_model.play_attack()


## Quick sideways shake when the creature takes a hit.
func play_hit() -> void:
	var t := create_tween()
	var step: float = 0.06 * (_model.radius if _model != null else 0.4)
	for i in 3:
		t.tween_property(_pivot, "position:x", step, 0.04)
		t.tween_property(_pivot, "position:x", -step, 0.04)
	t.tween_property(_pivot, "position:x", 0.0, 0.04)


func _frame(height: float, radius: float) -> void:
	var extent: float = maxf(height, radius * 2.5) * FILL
	var dist: float = extent * 0.5 / tan(deg_to_rad(_camera.fov * 0.5))
	var target := Vector3(0.0, height * 0.5, 0.0)
	_camera.look_at_from_position(target + Vector3(0.0, extent * 0.3, dist), target)
	_shadow.scale = Vector3(radius * 1.8, 1.0, radius * 1.8)
