extends Node3D
class_name SpawnZone
## Spawns wild creatures around this node.
##
## Picks from `creatures`, respecting each creature's spawn_time against the
## TimeOfDay autoload, keeps at most `max_alive` instances, and despawns any
## that no longer belong when the phase flips.
##
## Creatures are placed on the ground found by a downward raycast. Terrain3D
## only builds collision near the player (its collision radius, 64 m by
## default), so spawns are limited to `max_player_distance` from the player and
## creatures that wander or are left beyond it are unloaded; otherwise they'd
## fall through collision-less terrain and fill `max_alive` forever.

@export var creatures: Array[Creature] = []
@export var wild_creature_scene: PackedScene
@export var max_alive: int = 5
@export var spawn_radius: float = 12.0
@export var spawn_interval: float = 1.5
@export var active_radius: float = 0.0  ## only spawn when the player is within this (0 = always)
@export var max_player_distance: float = 56.0  ## keep inside Terrain3D's collision radius (64 m)
@export var spawn_attempts: int = 8            ## random points tried per spawn tick
@export var fall_limit: float = 20.0           ## free a creature that drops this far below its spawn point
@export var clear_radius: float = 18.0         ## scenery keeps this open area around the zone centre

const RAY_HEIGHT: float = 200.0
const GROUND_MASK: int = 1

var _alive: Array[Node] = []
var _timer: float = 0.0


func _ready() -> void:
	add_to_group("scatter_clear")
	TimeOfDay.phase_changed.connect(_on_phase_changed)


func _physics_process(delta: float) -> void:
	_prune()
	var player: Node3D = get_tree().get_first_node_in_group("player") as Node3D
	if not _player_in_range(player):
		# Unload this biome's creatures while the player is away (streaming).
		for n in _alive:
			n.queue_free()
		_alive.clear()
		return
	_unload_out_of_reach(player)
	_timer -= delta
	if _timer <= 0.0:
		_timer = spawn_interval
		_try_spawn(player)


func _player_in_range(player: Node3D) -> bool:
	if active_radius <= 0.0:
		return true
	if player == null:
		return false
	# Horizontal distance only — biomes are laid out in XZ and the player's Y
	# follows the terrain.
	return _flat(global_position).distance_to(_flat(player.global_position)) <= active_radius


## Free creatures that left the player's collision range or fell through it.
func _unload_out_of_reach(player: Node3D) -> void:
	for n in _alive:
		var wild := n as WildCreature
		if wild == null:
			continue
		var too_far: bool = player != null and _flat(wild.global_position).distance_to(_flat(player.global_position)) > max_player_distance
		var fell: bool = wild.global_position.y < wild.home_position().y - fall_limit
		if too_far or fell:
			wild.queue_free()
	_prune()


func _try_spawn(player: Node3D) -> void:
	if wild_creature_scene == null or creatures.is_empty() or _alive.size() >= max_alive:
		return

	var candidates: Array[Creature] = creatures.filter(
		func(c: Creature) -> bool: return c != null and TimeOfDay.allows_spawn(c.spawn_time)
	)
	if candidates.is_empty():
		return

	var point: Variant = _find_spawn_point(player)
	if point == null:
		return  # no ground with collision in reach this tick; try again later

	var data: Creature = candidates[randi() % candidates.size()]
	var instance: WildCreature = wild_creature_scene.instantiate()
	add_child(instance)
	instance.global_position = point
	instance.setup(data)
	_alive.append(instance)


## A random point in the zone, near enough to the player to have collision,
## dropped onto the ground. Returns null if no attempt hit ground.
func _find_spawn_point(player: Node3D) -> Variant:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for i in spawn_attempts:
		var angle: float = randf() * TAU
		var r: float = sqrt(randf()) * spawn_radius
		var xz := Vector2(global_position.x + cos(angle) * r, global_position.z + sin(angle) * r)
		if player != null and xz.distance_to(_flat(player.global_position)) > max_player_distance:
			continue
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(xz.x, global_position.y + RAY_HEIGHT, xz.y),
			Vector3(xz.x, global_position.y - RAY_HEIGHT, xz.y),
			GROUND_MASK)
		if player is CollisionObject3D:
			query.exclude = [(player as CollisionObject3D).get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var collider: Object = hit["collider"]
		if collider is Node and (collider as Node).is_in_group("scatter_obstacle"):
			continue  # landed on a tree trunk, not the ground
		return hit["position"] + Vector3(0.0, 0.1, 0.0)
	return null


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _prune() -> void:
	# Untyped parameter on purpose: freed objects can't convert to Node, and a
	# typed lambda would error instead of filtering them out.
	_alive = _alive.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())


func _on_phase_changed(_is_night: bool) -> void:
	_prune()  # drop freed creatures before casting
	for n in _alive:
		var wild := n as WildCreature
		if wild != null and wild.creature_data != null:
			if not TimeOfDay.allows_spawn(wild.creature_data.spawn_time):
				wild.queue_free()
	_prune()
