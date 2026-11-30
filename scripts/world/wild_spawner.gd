extends Node3D
class_name WildSpawner
## Keeps a few wild creatures around the player wherever they explore.
##
## Creatures spawn in a ring (SpawnConfig.ring_min..ring_max) around the
## player where the camera can't see them: outside the view, or inside it but
## hidden behind a tree or hill, favouring the way the player is heading so
## they step out of cover instead of popping in. The biome at the spawn point
## picks the creature from the config's weighted table and its level range; the biome the player
## stands in sets how many may be alive within the ring. Creatures
## beyond despawn_distance are removed, as are ones the time of day no longer
## allows. After any creature leaves (caught, defeated, despawned) the next
## spawn waits respawn_delay.
##
## Ground comes from a downward raycast: Terrain3D only has collision within
## ~64 m of the player, which is why the ring and despawn distance stay inside it.

signal creature_spawned(wild: WildCreature)
signal creature_removed(remaining: int)

@export var config: SpawnConfig
@export var wild_creature_scene: PackedScene
@export var spawn_attempts: int = 16  ## ring points tried per spawn
@export var fall_limit: float = 20.0  ## free a creature that drops this far below its spawn point

const RAY_HEIGHT: float = 200.0
const GROUND_MASK: int = 1
const SEA_LEVEL: float = 0.4  ## no spawns on the beach waterline or in the sea

var _alive: Array[Node] = []
var _cooldown: float = 0.0


func _ready() -> void:
	TimeOfDay.phase_changed.connect(_on_phase_changed)


func _physics_process(delta: float) -> void:
	if config == null or wild_creature_scene == null:
		return
	var player: Node3D = get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	_despawn_far(player)
	_prune()
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	var biome: int = BiomeMap.dominant(player.global_position.x, player.global_position.z)
	if _alive.size() >= config.max_total or _count_near(player) >= config.max_alive(biome):
		return
	if _try_spawn(player):
		_cooldown = config.fill_interval


## Wild creatures this spawner currently manages.
func alive() -> Array[Node]:
	_prune()
	return _alive


func _count_near(player: Node3D) -> int:
	var p: Vector2 = _flat(player.global_position)
	var n: int = 0
	for w in _alive:
		if _flat((w as Node3D).global_position).distance_to(p) <= config.ring_max:
			n += 1
	return n


func _despawn_far(player: Node3D) -> void:
	var p: Vector2 = _flat(player.global_position)
	for n: Variant in _alive:
		if not is_instance_valid(n):
			continue  # freed elsewhere (caught, defeated); casting it would error
		var wild := n as WildCreature
		if wild == null or wild.is_queued_for_deletion():
			continue
		if wild.in_battle():
			continue
		var far: bool = _flat(wild.global_position).distance_to(p) > config.despawn_distance
		var fell: bool = wild.global_position.y < wild.home_position().y - fall_limit
		if far or fell:
			wild.queue_free()


func _try_spawn(player: Node3D) -> bool:
	var point: Variant = _find_spawn_point(player)
	if point == null:
		return false  # no free ground this tick; try again next frame
	var biome: int = BiomeMap.dominant(point.x, point.z)
	var entry: SpawnEntry = config.pick(biome)
	if entry == null:
		return false
	var wild: WildCreature = wild_creature_scene.instantiate()
	add_child(wild)
	wild.global_position = point
	wild.rotation.y = randf() * TAU
	wild.setup(entry.creature, config.roll_level(biome), entry.rarity)
	_alive.append(wild)
	creature_spawned.emit(wild)
	return true


## A ground point in the ring around the player. Points the camera can see are
## skipped (unless something blocks the line of sight); of the rest, the one
## most toward where the player is heading wins (with some randomness).
func _find_spawn_point(player: Node3D) -> Variant:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var camera: Camera3D = get_viewport().get_camera_3d()
	var heading: Vector2 = _heading(player, camera)
	var best: Variant = null
	var best_score: float = -INF
	for i in spawn_attempts:
		var angle: float = randf() * TAU
		var r2: float = lerpf(config.ring_min * config.ring_min, config.ring_max * config.ring_max, randf())
		var dir := Vector2(cos(angle), sin(angle))
		var xz: Vector2 = _flat(player.global_position) + dir * sqrt(r2)
		var hit: Variant = _ground(space, player, xz)
		if hit == null:
			continue
		if camera != null and _visible(space, camera, player, hit):
			continue
		var score: float = dir.dot(heading) + randf() * 0.6
		if score > best_score:
			best_score = score
			best = hit
	return best


func _ground(space: PhysicsDirectSpaceState3D, player: Node3D, xz: Vector2) -> Variant:
	var y: float = player.global_position.y
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(xz.x, y + RAY_HEIGHT, xz.y), Vector3(xz.x, y - RAY_HEIGHT, xz.y), GROUND_MASK)
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return null
	var collider: Object = hit["collider"]
	if collider is Node and (collider as Node).is_in_group("scatter_obstacle"):
		return null  # a tree trunk, not the ground
	var pos: Vector3 = hit["position"]
	if pos.y < SEA_LEVEL:
		return null
	return pos + Vector3(0.0, 0.1, 0.0)


## True if the camera would see a creature standing at `pos` (in view and not
## hidden behind terrain or a trunk). Checks its middle and top.
func _visible(space: PhysicsDirectSpaceState3D, camera: Camera3D, player: Node3D, pos: Vector3) -> bool:
	for h: float in [0.5, 1.5]:
		var p: Vector3 = pos + Vector3.UP * h
		if not camera.is_position_in_frustum(p):
			continue
		var query := PhysicsRayQueryParameters3D.create(camera.global_position, p)
		if player is CollisionObject3D:
			query.exclude = [(player as CollisionObject3D).get_rid()]
		if space.intersect_ray(query).is_empty():
			return true
	return false


## Direction the player is moving, or the camera faces when standing still.
func _heading(player: Node3D, camera: Camera3D) -> Vector2:
	var body := player as CharacterBody3D
	if body != null and Vector2(body.velocity.x, body.velocity.z).length() > 0.5:
		return Vector2(body.velocity.x, body.velocity.z).normalized()
	if camera != null:
		var f: Vector3 = -camera.global_basis.z
		if Vector2(f.x, f.z).length() > 0.01:
			return Vector2(f.x, f.z).normalized()
	return Vector2.ZERO


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _prune() -> void:
	# Untyped parameter on purpose: freed objects can't convert to Node, and a
	# typed lambda would error instead of filtering them out.
	var before: int = _alive.size()
	_alive = _alive.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	if _alive.size() < before:
		_cooldown = maxf(_cooldown, config.respawn_delay if config != null else 0.0)
		creature_removed.emit(_alive.size())


func _on_phase_changed(_is_night: bool) -> void:
	for n: Variant in _alive:
		if not is_instance_valid(n):
			continue
		var wild := n as WildCreature
		if wild != null and wild.creature_data != null and not wild.in_battle():
			if not TimeOfDay.allows_spawn(wild.creature_data.spawn_time):
				wild.queue_free()
	_prune()
