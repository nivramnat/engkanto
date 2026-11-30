extends SceneTree
## Dev tool: builds a low-poly coconut palm from Godot primitives, merged into
## one ArrayMesh (trunk, fronds, coconuts = 3 surfaces) so the scatter can draw
## many of them with a MultiMesh.
##   godot_console --headless --path . -s res://tools/build_palm_tree.gd
## Writes res://scenes/world/props/palm_tree.tscn.

const OUT_PATH: String = "res://scenes/world/props/palm_tree.tscn"
const SEGMENTS: int = 8
const SEGMENT_HEIGHT: float = 0.72
const FRONDS: int = 8


func _initialize() -> void:
	var trunk := SurfaceTool.new()
	var fronds := SurfaceTool.new()
	var nuts := SurfaceTool.new()
	for st in [trunk, fronds, nuts]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Trunk: stacked tapered segments following a gentle curve.
	var top := Vector3.ZERO
	var lean: float = 0.0
	for i in SEGMENTS:
		var r0: float = lerpf(0.2, 0.12, float(i) / SEGMENTS)
		var r1: float = lerpf(0.2, 0.12, float(i + 1) / SEGMENTS)
		var seg := CylinderMesh.new()
		seg.bottom_radius = r0
		seg.top_radius = r1 * 0.92  # slight step between segments reads as bark rings
		seg.height = SEGMENT_HEIGHT
		seg.radial_segments = 7
		seg.rings = 1
		lean += 0.035 + 0.01 * i
		var basis := Basis(Vector3.BACK, -lean)
		var up: Vector3 = basis * Vector3.UP
		trunk.append_from(seg, 0, Transform3D(basis, top + up * SEGMENT_HEIGHT * 0.5))
		top += up * SEGMENT_HEIGHT

	# Crown: drooping fronds, each an inner and outer tapered blade.
	for i in FRONDS:
		var yaw: float = TAU * i / FRONDS + 0.3 * sin(i * 2.1)
		var droop: float = 0.25 + 0.15 * sin(i * 1.7)
		var inner := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.35 + droop * 0.5)
		var inner_len: float = 1.3
		fronds.append_from(_blade(0.45, 0.32, inner_len), 0, Transform3D(inner, top) * Transform3D(Basis(), Vector3(0, 0, inner_len * 0.5)))
		var tip_start: Vector3 = top + inner * Vector3(0, 0, inner_len)
		var outer := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.55 + droop)
		var outer_len: float = 1.5
		fronds.append_from(_blade(0.32, 0.05, outer_len), 0, Transform3D(outer, tip_start) * Transform3D(Basis(), Vector3(0, 0, outer_len * 0.5)))

	# A few coconuts under the crown.
	for i in 3:
		var nut := SphereMesh.new()
		nut.radius = 0.13
		nut.height = 0.26
		nut.radial_segments = 6
		nut.rings = 3
		var a: float = TAU * i / 3.0
		nuts.append_from(nut, 0, Transform3D(Basis(), top + Vector3(cos(a) * 0.17, -0.2, sin(a) * 0.17)))

	var mesh := ArrayMesh.new()
	var colors: Array[Color] = [Color(0.47, 0.35, 0.22), Color(0.27, 0.52, 0.18), Color(0.36, 0.25, 0.12)]
	var tools: Array[SurfaceTool] = [trunk, fronds, nuts]
	for i in tools.size():
		tools[i].generate_normals()
		tools[i].commit(mesh)
		var m := StandardMaterial3D.new()
		m.albedo_color = colors[i]
		m.roughness = 0.9
		if i == 1:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED  # thin fronds seen from below
		mesh.surface_set_material(i, m)

	var root := Node3D.new()
	root.name = "PalmTree"
	var mi := MeshInstance3D.new()
	mi.name = "Model"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	var err: Error = ResourceSaver.save(scene, OUT_PATH)
	print("%s -> %s" % [OUT_PATH, "OK" if err == OK else error_string(err)])
	root.free()
	quit()


## A flat tapered blade along +Z (a squashed 4-sided prism), centred on origin.
func _blade(base_width: float, tip_width: float, length: float) -> Mesh:
	var m := CylinderMesh.new()
	m.bottom_radius = base_width * 0.5
	m.top_radius = tip_width * 0.5
	m.height = length
	m.radial_segments = 4
	m.rings = 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Lay the prism along +Z and flatten it into a leaf.
	st.append_from(m, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.0, 1.0, 0.12)), Vector3.ZERO))
	return st.commit()
