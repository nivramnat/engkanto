extends Node3D
## Streams biome scenery (trees, bushes, grass) in a grid of chunks around the
## player. ScatterRules decides what grows where (prop sets, noise clusters,
## biome edge fade, footpaths, open areas around spawn zones and the hut).
##
## Android budget: trees are drawn as one MultiMesh per model per 48 m cell
## (small enough for Godot to pick lower mesh LODs, generated at import, for
## far groves); bushes and grass as one per model per chunk. Every MultiMesh
## has a visibility range (shorter in the foggy biomes) so distant scenery is
## culled. Trunk collision only exists in the 3x3 chunks around the player.
## Chunks build one per frame, nearest first, to avoid hitches while walking.

const B := BiomeMap.Biome
const CELL_SIZE: float = 48.0  ## render/LOD cell; chunk_size must be a multiple
const SPACING: float = 4.0     ## candidate grid; at most one tree or bush per cell
const TRUNK_HEIGHT: float = 4.0

@export var terrain_path: NodePath
@export var chunk_size: float = 96.0
@export var radius: int = 2
## Tree cull distance per biome (indexed by BiomeMap.Biome); the dense, foggy
## biomes hide their edge sooner. Scaled by `range_scale` (lower on weak phones).
@export var tree_range: Array[float] = [150.0, 125.0, 105.0, 160.0]
@export var bush_range: float = 55.0
@export var grass_range: float = 40.0
@export var range_scale: float = 1.0
@export var collision_radius: int = 1   ## chunks around the player with trunk collision

var _terrain: Node
var _player: Node3D
var _rules := ScatterRules.new()
var _loaded: Dictionary = {}          # Vector2i -> Node3D (chunk)
var _pending: Array[Vector2i] = []    # chunks waiting to be built, nearest first
var _current := Vector2i(999999, 999999)
var _parts: Dictionary = {}           # PackedScene -> Array of [Mesh, Transform3D]
var _shapes: Dictionary = {}          # trunk radius -> CylinderShape3D


func _ready() -> void:
	_terrain = get_node_or_null(terrain_path)


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	var pc := _chunk_of(_player.global_position)
	if pc != _current:
		_current = pc
		_refresh(pc)
	if not _pending.is_empty():
		var c: Vector2i = _pending.pop_front()
		_loaded[c] = _build_chunk(c)
		_update_collision(c)


func _chunk_of(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / chunk_size)), int(floor(pos.z / chunk_size)))


func _refresh(center: Vector2i) -> void:
	_rules.set_clear_zones(get_tree().get_nodes_in_group("scatter_clear"))
	var needed := {}
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			needed[center + Vector2i(dx, dz)] = true
	for c: Vector2i in _loaded.keys():
		if not needed.has(c):
			_loaded[c].queue_free()
			_loaded.erase(c)
		else:
			_update_collision(c)
	_pending.clear()
	for c: Vector2i in needed:
		if not _loaded.has(c):
			_pending.append(c)
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())


## Trunk collision only near the player; disabled bodies leave the physics world.
func _update_collision(c: Vector2i) -> void:
	var near: bool = maxi(absi(c.x - _current.x), absi(c.y - _current.y)) <= collision_radius
	for body in _loaded[c].get_meta("bodies", []):
		(body as Node).process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED


func _height(x: float, z: float) -> float:
	if _terrain != null:
		var h: float = _terrain.get_data().get_height(Vector3(x, 0.0, z))
		if is_finite(h):
			return h
	return 0.0


func _build_chunk(c: Vector2i) -> Node3D:
	var mid := Vector2(c.x + 0.5, c.y + 0.5) * chunk_size
	var chunk := Node3D.new()
	chunk.position = Vector3(mid.x, _height(mid.x, mid.y), mid.y)
	add_child(chunk)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c)
	var bodies: Array[StaticBody3D] = []
	var bushes: Dictionary = {}  # PackedScene -> Array[Transform3D] (chunk-local)
	var cells: int = maxi(1, int(round(chunk_size / CELL_SIZE)))
	for j in cells:
		for i in cells:
			var corner := Vector2(c.x * chunk_size + i * CELL_SIZE, c.y * chunk_size + j * CELL_SIZE)
			var body: StaticBody3D = _build_cell(chunk, corner, bushes, rng)
			if body != null:
				bodies.append(body)
	for scene: PackedScene in bushes:
		_add_multimesh(chunk, scene, bushes[scene], bush_range * range_scale, false)
	_add_grass(chunk, mid, rng)
	chunk.set_meta("bodies", bodies)
	return chunk


## Trees for one 48 m cell (own node, own MultiMeshes); bushes are added to the
## chunk-wide `bushes` batches. Returns the cell's trunk collision body.
func _build_cell(chunk: Node3D, corner: Vector2, bushes: Dictionary, rng: RandomNumberGenerator) -> StaticBody3D:
	var mid: Vector2 = corner + Vector2.ONE * CELL_SIZE * 0.5
	var cell := Node3D.new()
	chunk.add_child(cell)
	cell.global_position = Vector3(mid.x, _height(mid.x, mid.y), mid.y)
	var segments: PackedVector2Array = _rules.paths_near(Rect2(corner, Vector2.ONE * CELL_SIZE), ScatterRules.PATH_SOFT)
	var trees: Dictionary = {}   # PackedScene -> Array[Transform3D] (cell-local)
	var trunks: Array[Vector3] = []  # local position; radius kept in `trunk_r`
	var trunk_r: Array[float] = []
	var steps: int = int(CELL_SIZE / SPACING)
	for gz in steps:
		for gx in steps:
			var px: float = corner.x + (gx + rng.randf()) * SPACING
			var pz: float = corner.y + (gz + rng.randf()) * SPACING
			var w := BiomeMap.weights(px, pz)
			var chance: Vector2 = _rules.density(px, pz, w, segments)
			var roll: float = rng.randf()
			var is_tree: bool = roll < chance.x
			if not is_tree and roll >= chance.x + chance.y:
				continue
			var y: float = _height(px, pz)
			if y < (0.25 if is_tree else 0.1):
				continue  # nothing grows in the sea
			var list: Array = (ScatterRules.TREES if is_tree else ScatterRules.BUSHES)[_pick_biome(w, rng)]
			var def: Dictionary = list[rng.randi() % list.size()]
			var s: float = rng.randf_range(def["scale"].x, def["scale"].y)
			var origin: Vector3 = cell.global_position if is_tree else chunk.position
			var local := Vector3(px, y, pz) - origin
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), local)
			var batch: Dictionary = trees if is_tree else bushes
			if not batch.has(def["scene"]):
				batch[def["scene"]] = []
			batch[def["scene"]].append(xf)
			if is_tree and def["trunk"] > 0.0:
				trunks.append(local)
				trunk_r.append(def["trunk"] * s)
	var range_end: float = tree_range[BiomeMap.dominant(mid.x, mid.y)] * range_scale
	for scene: PackedScene in trees:
		_add_multimesh(cell, scene, trees[scene], range_end, true)
	return _add_trunks(cell, trunks, trunk_r)


## Biome whose prop set a spot uses, picked by weight so edges mix naturally.
func _pick_biome(w: PackedFloat32Array, rng: RandomNumberGenerator) -> int:
	var r: float = rng.randf()
	for i in BiomeMap.COUNT:
		r -= w[i]
		if r <= 0.0:
			return i
	return BiomeMap.COUNT - 1  # rounding left r a hair above 0


func _add_multimesh(cell: Node3D, scene: PackedScene, xforms: Array, range_end: float, shadows: bool) -> void:
	for part: Array in _parts_of(scene):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, (xforms[i] as Transform3D) * (part[1] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = 10.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cell.add_child(mmi)


func _add_grass(chunk: Node3D, mid: Vector2, rng: RandomNumberGenerator) -> void:
	var dom: int = BiomeMap.dominant(mid.x, mid.y)
	var xforms: Array[Transform3D] = []
	for i in ScatterRules.GRASS_PER_CHUNK[dom]:
		var px: float = mid.x + (rng.randf() - 0.5) * chunk_size
		var pz: float = mid.y + (rng.randf() - 0.5) * chunk_size
		if rng.randf() > BiomeMap.weights(px, pz)[dom]:
			continue  # thin out toward other biomes
		var y: float = _height(px, pz)
		if y < 0.1:
			continue
		var s: float = rng.randf_range(0.6, 1.1)
		xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s),
			Vector3(px, y, pz) - chunk.position))
	if not xforms.is_empty():
		_add_multimesh(chunk, ScatterRules.GRASS[dom], xforms, grass_range * range_scale, false)


## One static body per cell holding a cylinder per trunk; in "scatter_obstacle"
## so spawners can tell trees from ground.
func _add_trunks(cell: Node3D, trunks: Array[Vector3], radii: Array[float]) -> StaticBody3D:
	if trunks.is_empty():
		return null
	var body := StaticBody3D.new()
	body.add_to_group("scatter_obstacle")
	cell.add_child(body)
	for i in trunks.size():
		var shape := CollisionShape3D.new()
		shape.shape = _trunk_shape(radii[i])
		shape.position = trunks[i] + Vector3(0.0, TRUNK_HEIGHT * 0.5, 0.0)
		body.add_child(shape)
	return body


func _trunk_shape(r: float) -> CylinderShape3D:
	var key: float = snappedf(r, 0.05)
	if not _shapes.has(key):
		var s := CylinderShape3D.new()
		s.radius = key
		s.height = TRUNK_HEIGHT
		_shapes[key] = s
	return _shapes[key]


## Every mesh in a model with its transform relative to the model root, so
## multi-part models and any scale baked into the glTF are kept. Cached.
func _parts_of(scene: PackedScene) -> Array:
	if _parts.has(scene):
		return _parts[scene]
	var inst: Node = scene.instantiate()
	var out: Array = []
	_collect(inst, Transform3D.IDENTITY, out, true)
	inst.free()
	_parts[scene] = out
	return out


func _collect(n: Node, parent_xf: Transform3D, out: Array, is_root: bool) -> void:
	var xf: Transform3D = parent_xf
	if n is Node3D and not is_root:
		xf = parent_xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([(n as MeshInstance3D).mesh, xf])
	for child in n.get_children():
		_collect(child, xf, out, false)
