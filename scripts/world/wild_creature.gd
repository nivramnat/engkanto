extends CharacterBody3D
class_name WildCreature
## A visible wild engkanto in the overworld.
##
## Shows the creature's model (Creature.model_scene) with a billboarded name
## label; collision and label height follow the model's size. Wanders randomly around its spawn point, pausing between hops, and holds
## still when the player comes close. Touching the player fires `touched`.

signal touched(creature: Creature)

@export var wander_speed: float = 1.5
@export var wander_radius: float = 4.0
@export var stop_distance: float = 3.0
@export var turn_speed: float = 8.0

const ENCOUNTER_COOLDOWN: float = 2.0  ## seconds after a run/loss before it can trigger again

var creature_data: Creature
var level: int = 3  ## rolled by the spawner from the biome's level range
var rarity: SpawnEntry.Rarity = SpawnEntry.Rarity.COMMON
var _battle_wild: CreatureInstance  ## set while a battle against this creature is open
var _encounter_cooldown: float = 0.0
var _home: Vector3
var _target: Vector3
var _idle_timer: float = 0.0
var _player: Node3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _model: CreatureModel

@onready var _body_shape: CollisionShape3D = $CollisionShape3D
@onready var _label: Label3D = $NameLabel
@onready var _touch_area: Area3D = $TouchArea
@onready var _touch_shape: CollisionShape3D = $TouchArea/CollisionShape3D


func _ready() -> void:
	_touch_area.body_entered.connect(_on_body_entered)


## Assign the creature this instance represents, its level and spawn rarity
## (which scales the XP it gives). Call right after adding the node to the
## tree and positioning it.
func setup(data: Creature, p_level: int = 3, p_rarity: SpawnEntry.Rarity = SpawnEntry.Rarity.COMMON) -> void:
	creature_data = data
	level = p_level
	rarity = p_rarity
	_home = global_position
	_target = global_position
	_label.text = "%s  Lv %d" % [data.name, level]
	if data.model_scene == null:
		push_warning("%s has no model_scene" % data.name)
		return
	_model = data.model_scene.instantiate() as CreatureModel
	add_child(_model)
	_fit_to_model(_model.height, _model.radius)


## Size the body capsule, touch sphere and label to the model (a Kapre is ~6x
## a Duwende's height). Shapes are made fresh so instances don't share them.
func _fit_to_model(height: float, radius: float) -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = maxf(height, radius * 2.0)
	_body_shape.shape = capsule
	_body_shape.position.y = capsule.height * 0.5
	var touch := SphereShape3D.new()
	touch.radius = maxf(1.0, radius + 0.8)
	_touch_shape.shape = touch
	_touch_shape.position.y = capsule.height * 0.5
	_label.position.y = height + 0.35


## True while a battle against this creature is open (spawners leave it be).
func in_battle() -> bool:
	return _battle_wild != null


## Where this creature spawned (its wander centre).
func home_position() -> Vector3:
	return _home


func _physics_process(delta: float) -> void:
	if _encounter_cooldown > 0.0:
		_encounter_cooldown -= delta
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")

	if _player != null and _flat_distance_to(_player.global_position) < stop_distance:
		# Freeze and watch the player.
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_animate()
		return

	if _idle_timer > 0.0:
		_idle_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		var to_target: Vector3 = _target - global_position
		to_target.y = 0.0
		if to_target.length() < 0.4:
			_idle_timer = randf_range(0.5, 2.0)
			_pick_target()
			velocity.x = 0.0
			velocity.z = 0.0
		else:
			var dir: Vector3 = to_target.normalized()
			velocity.x = dir.x * wander_speed
			velocity.z = dir.z * wander_speed
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), turn_speed * delta)

	move_and_slide()
	_animate()


func _animate() -> void:
	if _model != null:
		_model.set_moving(Vector2(velocity.x, velocity.z).length() > 0.1)


func _pick_target() -> void:
	var angle: float = randf() * TAU
	var r: float = sqrt(randf()) * wander_radius
	_target = _home + Vector3(cos(angle) * r, 0.0, sin(angle) * r)


func _flat_distance_to(point: Vector3) -> float:
	var a: Vector3 = Vector3(global_position.x, 0.0, global_position.z)
	var b: Vector3 = Vector3(point.x, 0.0, point.z)
	return a.distance_to(b)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player") or creature_data == null:
		return
	if _battle_wild != null or _encounter_cooldown > 0.0:
		return
	var wild := CreatureInstance.create(creature_data, level)
	wild.rarity = rarity
	if not GameState.start_battle(wild):
		return
	print("Encountered wild %s!" % creature_data.name)
	_battle_wild = wild
	GameState.battle_finished.connect(_on_battle_finished)
	touched.emit(creature_data)


func _on_battle_finished(result: String, wild: CreatureInstance) -> void:
	if wild != _battle_wild:
		return
	GameState.battle_finished.disconnect(_on_battle_finished)
	_battle_wild = null
	if result == "win" or result == "caught":
		queue_free()  # defeated or bound: gone from the overworld
	else:
		# Ran or lost: stay, but give the player a moment to walk away.
		_encounter_cooldown = ENCOUNTER_COOLDOWN
