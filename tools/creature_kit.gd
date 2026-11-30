extends RefCounted
## Helpers for tools/build_creature_models.gd: low-poly primitive parts,
## materials, and keyframe helpers that write an AnimationPlayer library.
## One kit builds one creature scene.

const MODEL_SCRIPT: Script = preload("res://scripts/creatures/creature_model.gd")

var root: Node3D
var _lib := AnimationLibrary.new()
var _rest: Dictionary = {}  # NodePath -> rest value of every animated property


func _init(scene_name: String, height: float, radius: float) -> void:
	root = Node3D.new()
	root.name = scene_name
	root.set_script(MODEL_SCRIPT)
	root.set("height", height)
	root.set("radius", radius)


# --- materials and meshes ------------------------------------------------------

static func mat(color: Color, roughness: float = 0.85, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission_energy
	return m


## Low segment counts keep the faceted low-poly look and the vertex count tiny.
static func ball(r: float, segments: int = 8) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segments
	m.rings = maxi(3, segments / 2)
	return m


## Cylinder/cone; a radius of 0 makes a point (top is +Y).
static func cone(bottom: float, top: float, h: float, segments: int = 8) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = h
	m.radial_segments = segments
	m.rings = 1
	return m


static func capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	m.radial_segments = 6
	m.rings = 2
	return m


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


# --- nodes ---------------------------------------------------------------------

func pivot(parent: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	n.rotation_degrees = rot_deg
	parent.add_child(n)
	return n


func part(parent: Node3D, node_name: String, mesh: Mesh, material: Material, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi


# --- animation -----------------------------------------------------------------

func anim(anim_name: String, length: float, loop: bool) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	_lib.add_animation(anim_name, a)
	return a


func _path(node: Node, prop: String) -> NodePath:
	var names: PackedStringArray = []
	var n: Node = node
	while n != root:
		names.insert(0, n.name)
		n = n.get_parent()
	return NodePath("%s:%s" % ["/".join(names) if not names.is_empty() else ".", prop])


func _track(a: Animation, path: NodePath) -> int:
	var t: int = a.find_track(path, Animation.TYPE_VALUE)
	if t == -1:
		t = a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(t, path)
		a.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
	return t


## Key `prop` at time `t` to its rest value plus `offset`.
func key(a: Animation, node: Node, prop: String, t: float, offset: Variant) -> void:
	var path: NodePath = _path(node, prop)
	if not _rest.has(path):
		_rest[path] = node.get(prop)
	a.track_insert_key(_track(a, path), t, _rest[path] + offset)


## Pose keys: `poses` is [[time, offset], ...]. Rotation offsets are in degrees.
func keys(a: Animation, node: Node, prop: String, poses: Array) -> void:
	for p: Array in poses:
		var offset: Variant = p[1]
		if prop == "rotation":
			offset = Vector3(deg_to_rad(offset.x), deg_to_rad(offset.y), deg_to_rad(offset.z))
		key(a, node, prop, p[0], offset)


## Looping sine: rest + amp * sin(2π·cycles·t/length + phase), sampled per cycle.
func osc(a: Animation, node: Node, prop: String, amp: Variant, cycles: int = 1, phase: float = 0.0) -> void:
	if prop == "rotation":
		amp = Vector3(deg_to_rad(amp.x), deg_to_rad(amp.y), deg_to_rad(amp.z))
	var n: int = 8 * cycles
	for i in n + 1:
		key(a, node, prop, a.length * i / n, amp * sin(TAU * cycles * i / n + phase))


## Give every animation a key for every animated property (so blends never
## leave a part stuck in another animation's pose), add RESET, attach the
## AnimationPlayer and save the scene.
func save(path: String) -> Error:
	var reset := Animation.new()
	reset.length = 0.001
	for p: NodePath in _rest:
		reset.track_insert_key(_track(reset, p), 0.0, _rest[p])
		for anim_name in _lib.get_animation_list():
			var a: Animation = _lib.get_animation(anim_name)
			if a.find_track(p, Animation.TYPE_VALUE) == -1:
				a.track_insert_key(_track(a, p), 0.0, _rest[p])
	_lib.add_animation("RESET", reset)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.add_animation_library("", _lib)
	player.autoplay = "idle"
	root.add_child(player)
	_own(root)
	var scene := PackedScene.new()
	var err: Error = scene.pack(root)
	if err == OK:
		err = ResourceSaver.save(scene, path)
	root.free()
	return err


func _own(n: Node) -> void:
	for c in n.get_children():
		c.owner = root
		_own(c)
