extends CharacterBody3D
## Third-person player controller.
##
## Movement uses the project input map (move_forward/back/left/right, run),
## resolved relative to the camera yaw. The SpringArm3D camera orbits the
## player: right-mouse drag on PC, swipe on the right half of the screen on
## touch. On touch devices movement also comes from the on-screen joystick.
## The visible model turns smoothly toward the movement direction and is
## animated by an AnimationTree: an Idle/Walk/Run blend space driven by ground
## speed, plus Jump and Fall states driven by the conditions set below.

@export var walk_speed: float = 4.0
@export var run_speed: float = 7.0
@export var jump_velocity: float = 5.0
@export var air_acceleration: float = 12.0    ## how fast air movement responds (lower = less control)
@export var turn_speed: float = 12.0          ## how fast the body faces its movement direction
@export var mouse_sensitivity: float = 0.005  ## radians of camera rotation per pixel of mouse motion
@export var touch_sensitivity: float = 0.004  ## radians of camera rotation per pixel of swipe
@export var min_pitch_deg: float = -60.0
@export var max_pitch_deg: float = 20.0
@export var fall_anim_delay: float = 0.2      ## seconds off the floor (without jumping) before the fall pose plays

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _joystick_input: Vector2 = Vector2.ZERO
var _pending_swipe: Vector2 = Vector2.ZERO    ## touch rotation accumulated between physics frames
var _jump_requested: bool = false             ## set by the on-screen jump button for one physics frame
var _air_time: float = 0.0                    ## seconds since last on the floor (filters small terrain bumps)
var _jumped: bool = false                     ## airborne because of a jump (not a ledge or bump); cleared on landing

@onready var _camera_yaw: Node3D = $CameraYaw
@onready var _spring_arm: SpringArm3D = $CameraYaw/SpringArm3D
@onready var _model: Node3D = $Model
@onready var _anim_tree: AnimationTree = $AnimationTree


func _ready() -> void:
	add_to_group("player")
	_restore_from_save()

	# Keep the spring arm from colliding with the player's own body.
	_spring_arm.add_excluded_object(get_rid())

	var joystick := get_node_or_null("TouchControls/VirtualJoystick")
	if joystick != null:
		joystick.direction_changed.connect(_on_joystick_direction_changed)
	var swipe_area := get_node_or_null("TouchControls/CameraTouchArea")
	if swipe_area != null:
		swipe_area.swiped.connect(_on_camera_swiped)
	var jump_button := get_node_or_null("TouchControls/JumpButton")
	if jump_button != null:
		jump_button.pressed.connect(_on_jump_button_pressed)


## Place the player where the loaded save left them (no-op on a new game).
func _restore_from_save() -> void:
	var saved: Dictionary = SaveManager.take_pending_player()
	var pos: Variant = saved.get("position")
	if pos is Array and pos.size() == 3:
		# Small lift so we settle onto the terrain even if its streamed
		# collision appears a frame after we do.
		global_position = Vector3(float(pos[0]), float(pos[1]) + 0.5, float(pos[2]))
	if saved.has("camera_yaw"):
		_camera_yaw.rotation.y = float(saved["camera_yaw"])


func get_camera_yaw() -> float:
	return _camera_yaw.rotation.y


func _on_joystick_direction_changed(direction: Vector2) -> void:
	_joystick_input = direction


func _on_camera_swiped(relative: Vector2) -> void:
	_pending_swipe += relative * touch_sensitivity


func _on_jump_button_pressed() -> void:
	_jump_requested = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_action_pressed("camera_rotate"):
		_rotate_camera(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)


func _rotate_camera(yaw_delta: float, pitch_delta: float) -> void:
	_camera_yaw.rotate_y(yaw_delta)
	var pitch: float = _spring_arm.rotation.x + pitch_delta
	_spring_arm.rotation.x = clampf(pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func _physics_process(delta: float) -> void:
	if _pending_swipe != Vector2.ZERO:
		_rotate_camera(-_pending_swipe.x, -_pending_swipe.y)
		_pending_swipe = Vector2.ZERO

	var on_floor: bool = is_on_floor()
	if not on_floor:
		velocity.y -= _gravity * delta

	# Jump only from the floor; the button request lasts a single frame.
	if (Input.is_action_just_pressed("jump") or _jump_requested) and on_floor:
		velocity.y = jump_velocity
		_jumped = true
	_jump_requested = false

	# Keyboard/gamepad plus the touch joystick, clamped to a unit length.
	var move_input: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	move_input += _joystick_input
	move_input = move_input.limit_length(1.0)

	var direction: Vector3 = _camera_yaw.global_transform.basis * Vector3(move_input.x, 0.0, move_input.y)
	direction.y = 0.0
	if direction.length() > 0.001:
		direction = direction.normalized()
	else:
		direction = Vector3.ZERO

	var speed: float = run_speed if Input.is_action_pressed("run") else walk_speed
	var target_x: float = direction.x * speed
	var target_z: float = direction.z * speed
	if on_floor:
		# Snappy, fully-responsive ground control.
		velocity.x = target_x
		velocity.z = target_z
	else:
		# Reduced air control so movement eases rather than snaps mid-jump.
		velocity.x = move_toward(velocity.x, target_x, air_acceleration * delta)
		velocity.z = move_toward(velocity.z, target_z, air_acceleration * delta)

	if direction.length() > 0.001:
		var target_yaw: float = atan2(direction.x, direction.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, turn_speed * delta)

	move_and_slide()
	_update_animation(delta)


## Feed the AnimationTree: horizontal speed drives the Idle/Walk/Run blend
## space; airborne state picks Jump (rising), Fall (descending) or back to Move.
func _update_animation(delta: float) -> void:
	var grounded: bool = is_on_floor()
	_air_time = 0.0 if grounded else _air_time + delta
	if grounded and velocity.y <= 0.0:
		_jumped = false
	var ground_speed: float = Vector2(velocity.x, velocity.z).length()
	_anim_tree.set("parameters/Move/blend_position", ground_speed)
	_anim_tree.set("parameters/conditions/landed", grounded)
	_anim_tree.set("parameters/conditions/jumped", _jumped and not grounded and velocity.y > 0.0)
	_anim_tree.set("parameters/conditions/falling", not grounded and velocity.y <= 0.0)
	_anim_tree.set("parameters/conditions/fell", not grounded and velocity.y < 0.0 and _air_time > fall_anim_delay)
