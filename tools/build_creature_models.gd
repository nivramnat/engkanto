extends SceneTree
## Dev tool: builds the low-poly creature model scenes from Godot primitives.
##   godot_console --headless --path . -s res://tools/build_creature_models.gd
## Writes duwende.tscn, kapre.tscn and tiyanak.tscn into OUT_DIR. Each root uses
## scripts/creatures/creature_model.gd and has idle / walk / attack animations.
## Models face +Z; positive X rotation leans a part forward.

const Kit := preload("res://tools/creature_kit.gd")
const OUT_DIR: String = "res://scenes/creatures"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_report("duwende", _duwende())
	_report("kapre", _kapre())
	_report("tiyanak", _tiyanak())
	quit()


func _report(creature: String, err: Error) -> void:
	print("%s/%s.tscn -> %s" % [OUT_DIR, creature, "OK" if err == OK else error_string(err)])


# --- Duwende: knee-high, round body, big pointed red hat, long white beard -----

func _duwende() -> Error:
	var k := Kit.new("Duwende", 0.85, 0.25)
	var skin := Kit.mat(Color(0.86, 0.64, 0.5))
	var tunic := Kit.mat(Color(0.33, 0.42, 0.2))
	var dark := Kit.mat(Color(0.3, 0.19, 0.1))
	var red := Kit.mat(Color(0.78, 0.1, 0.07), 0.7)
	var white := Kit.mat(Color(0.95, 0.94, 0.9))
	var black := Kit.mat(Color(0.05, 0.04, 0.04), 0.4)

	var legs: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var leg := k.pivot(k.root, "Leg%s" % _side(side), Vector3(0.08 * side, 0.12, 0.0))
		k.part(leg, "Shin", Kit.cone(0.045, 0.045, 0.1, 6), dark, Vector3(0, -0.05, 0))
		k.part(leg, "Foot", Kit.ball(0.05, 6), dark, Vector3(0, -0.1, 0.03), Vector3.ZERO, Vector3(1, 0.6, 1.5))
		legs.append(leg)

	var body := k.pivot(k.root, "Body", Vector3.ZERO)
	k.part(body, "Torso", Kit.ball(0.2), tunic, Vector3(0, 0.26, 0), Vector3.ZERO, Vector3(1, 0.9, 1))
	k.part(body, "Belt", Kit.cone(0.185, 0.185, 0.035), dark, Vector3(0, 0.21, 0))
	var head := k.pivot(body, "Head", Vector3(0, 0.47, 0))
	k.part(head, "Face", Kit.ball(0.12), skin, Vector3.ZERO)
	k.part(head, "Nose", Kit.ball(0.04, 6), Kit.mat(Color(0.9, 0.52, 0.44)), Vector3(0, -0.01, 0.12))
	for side: float in [-1.0, 1.0]:
		k.part(head, "Eye%s" % _side(side), Kit.ball(0.018, 6), black, Vector3(0.045 * side, 0.03, 0.105))
	k.part(head, "Moustache", Kit.ball(0.05, 6), white, Vector3(0, -0.045, 0.11), Vector3.ZERO, Vector3(1.7, 0.5, 0.8))
	# Long beard: a flattened inverted cone hanging from the chin over the belly.
	var beard := k.pivot(head, "Beard", Vector3(0, -0.07, 0.1), Vector3(-28, 0, 0))
	k.part(beard, "Hair", Kit.cone(0.0, 0.11, 0.36, 7), white, Vector3(0, -0.17, 0), Vector3.ZERO, Vector3(1, 1, 0.65))
	var hat := k.pivot(head, "Hat", Vector3(0, 0.07, -0.01), Vector3(-8, 0, 0))
	k.part(hat, "Brim", Kit.cone(0.16, 0.16, 0.03), red, Vector3.ZERO)
	k.part(hat, "Cone", Kit.cone(0.14, 0.05, 0.3), red, Vector3(0, 0.16, 0))
	var tip := k.pivot(hat, "Tip", Vector3(0, 0.3, 0), Vector3(-35, 0, 0))
	k.part(tip, "Point", Kit.cone(0.05, 0.0, 0.2), red, Vector3(0, 0.1, 0))

	var arms: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var arm := k.pivot(body, "Arm%s" % _side(side), Vector3(0.18 * side, 0.32, 0), Vector3(0, 0, 18 * side))
		k.part(arm, "Sleeve", Kit.capsule(0.035, 0.13), tunic, Vector3(0, -0.06, 0))
		k.part(arm, "Hand", Kit.ball(0.03, 6), skin, Vector3(0, -0.13, 0))
		arms.append(arm)

	var idle := k.anim("idle", 1.6, true)
	k.osc(idle, body, "position", Vector3(0, 0.015, 0))
	k.osc(idle, body, "rotation", Vector3(0, 0, 3))
	k.osc(idle, tip, "rotation", Vector3(6, 0, 4), 1, 0.8)
	k.osc(idle, beard, "rotation", Vector3(4, 0, 0), 1, 0.4)
	for i in 2:
		k.osc(idle, arms[i], "rotation", Vector3(6, 0, 0), 1, PI * i)

	var walk := k.anim("walk", 0.5, true)
	k.osc(walk, body, "position", Vector3(0, 0.025, 0), 2)
	k.osc(walk, body, "rotation", Vector3(4, 0, 6))
	k.osc(walk, tip, "rotation", Vector3(10, 0, 8), 1, 1.2)
	for i in 2:
		k.osc(walk, legs[i], "rotation", Vector3(35, 0, 0), 1, PI * i)
		k.osc(walk, arms[i], "rotation", Vector3(30, 0, 0), 1, PI * (1 - i))

	var attack := k.anim("attack", 0.6, false)
	k.keys(attack, body, "position", [[0.0, Vector3.ZERO], [0.15, Vector3(0, 0, -0.05)], [0.3, Vector3(0, 0.08, 0.2)], [0.6, Vector3.ZERO]])
	k.keys(attack, body, "rotation", [[0.0, Vector3.ZERO], [0.15, Vector3(-15, 0, 0)], [0.3, Vector3(25, 0, 0)], [0.6, Vector3.ZERO]])
	k.keys(attack, tip, "rotation", [[0.0, Vector3.ZERO], [0.3, Vector3(-30, 0, 0)], [0.45, Vector3(20, 0, 0)], [0.6, Vector3.ZERO]])
	for arm in arms:
		k.keys(attack, arm, "rotation", [[0.0, Vector3.ZERO], [0.15, Vector3(-150, 0, 0)], [0.3, Vector3(-60, 0, 0)], [0.6, Vector3.ZERO]])
	return k.save("%s/duwende.tscn" % OUT_DIR)


# --- Kapre: very tall, dark hairy body, broad shoulders, long arms, cigar ------

func _kapre() -> Error:
	var k := Kit.new("Kapre", 3.1, 0.65)
	var hair := Kit.mat(Color(0.2, 0.13, 0.08), 1.0)
	var hair_dark := Kit.mat(Color(0.13, 0.08, 0.05), 1.0)
	var skin := Kit.mat(Color(0.32, 0.21, 0.14))
	var tan := Kit.mat(Color(0.55, 0.38, 0.2))
	var eyes := Kit.mat(Color(1.0, 0.75, 0.3), 0.5, 1.5)

	var legs: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var leg := k.pivot(k.root, "Leg%s" % _side(side), Vector3(0.3 * side, 1.15, 0))
		k.part(leg, "Thigh", Kit.ball(0.24, 6), hair, Vector3(0, -0.35, 0), Vector3(0, 20 * side, 0), Vector3(1, 1.7, 1))
		k.part(leg, "Shin", Kit.ball(0.2, 6), hair_dark, Vector3(0, -0.8, 0), Vector3(0, -15 * side, 0), Vector3(1, 1.8, 1))
		k.part(leg, "Foot", Kit.box(Vector3(0.3, 0.14, 0.42)), skin, Vector3(0, -1.08, 0.08))
		legs.append(leg)

	var body := k.pivot(k.root, "Body", Vector3.ZERO)
	k.part(body, "Hips", Kit.ball(0.42, 6), hair_dark, Vector3(0, 1.25, 0), Vector3(0, 15, 0), Vector3(1.2, 0.8, 1))
	# Layered rough shapes: a few low-poly blobs at odd angles make the shaggy torso.
	k.part(body, "Belly", Kit.ball(0.5, 6), hair, Vector3(0, 1.65, 0.02), Vector3(10, 25, 5), Vector3(1.05, 1, 0.85))
	k.part(body, "Chest", Kit.ball(0.55, 6), hair, Vector3(0, 2.05, 0), Vector3(-5, 10, 0), Vector3(1.5, 0.8, 0.9))
	k.part(body, "Back", Kit.ball(0.45, 5), hair_dark, Vector3(0, 1.9, -0.18), Vector3(0, 35, 12), Vector3(1.3, 1.1, 0.8))
	for side: float in [-1.0, 1.0]:
		k.part(body, "Shoulder%s" % _side(side), Kit.ball(0.32, 6), hair, Vector3(0.62 * side, 2.18, 0), Vector3(15, 30 * side, 0))
	# Fur tufts: drooping cones over the chest, back and shoulders.
	var tufts: Array = [
		[Vector3(-0.3, 1.75, 0.38), 10], [Vector3(0.25, 1.7, 0.4), -8], [Vector3(0.0, 1.5, 0.4), 4],
		[Vector3(-0.45, 1.95, -0.3), 25], [Vector3(0.4, 1.9, -0.32), -20], [Vector3(0.0, 1.6, -0.38), 0],
		[Vector3(-0.7, 2.0, 0.1), 30], [Vector3(0.7, 2.0, 0.08), -30],
	]
	for i in tufts.size():
		var t: Array = tufts[i]
		k.part(body, "Tuft%d" % i, Kit.cone(0.0, 0.16, 0.45, 5), hair_dark, t[0], Vector3(0, i * 40, t[1]))

	var head := k.pivot(body, "Head", Vector3(0, 2.48, 0.06))
	k.part(head, "Face", Kit.ball(0.27, 7), skin, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.1, 1))
	k.part(head, "Mane", Kit.ball(0.33, 6), hair, Vector3(0, 0.07, -0.09), Vector3(0, 20, 0), Vector3(1.1, 1.2, 1))
	k.part(head, "Brow", Kit.box(Vector3(0.36, 0.06, 0.1)), hair_dark, Vector3(0, 0.08, 0.22), Vector3(10, 0, 0))
	for side: float in [-1.0, 1.0]:
		k.part(head, "Eye%s" % _side(side), Kit.ball(0.035, 6), eyes, Vector3(0.09 * side, 0.02, 0.24))
	for i in 3:
		k.part(head, "Beard%d" % i, Kit.cone(0.0, 0.1, 0.35, 5), hair_dark, Vector3((i - 1) * 0.11, -0.3, 0.14), Vector3(-15, 0, (i - 1) * -12))
	var cigar := k.pivot(head, "Cigar", Vector3(0.08, -0.11, 0.24), Vector3(10, 20, 0))
	k.part(cigar, "Stick", Kit.cone(0.025, 0.025, 0.28, 6), tan, Vector3(0, 0, 0.14), Vector3(90, 0, 0))
	var ember := k.part(cigar, "Ember", Kit.ball(0.032, 6), Kit.mat(Color(1.0, 0.35, 0.05), 0.5, 6.0), Vector3(0, 0, 0.29))
	var glow := OmniLight3D.new()
	glow.name = "EmberLight"
	glow.light_color = Color(1.0, 0.45, 0.15)
	glow.light_energy = 0.8
	glow.omni_range = 1.4
	glow.position = Vector3(0, 0, 0.32)
	cigar.add_child(glow)
	cigar.add_child(_smoke())

	var arms: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var arm := k.pivot(body, "Arm%s" % _side(side), Vector3(0.75 * side, 2.15, 0), Vector3(0, 0, 8 * side))
		k.part(arm, "Upper", Kit.ball(0.18, 6), hair, Vector3(0, -0.42, 0), Vector3(0, 25, 0), Vector3(1, 2.6, 1))
		k.part(arm, "Fore", Kit.ball(0.16, 6), hair_dark, Vector3(0, -1.05, 0.03), Vector3(0, -20, 0), Vector3(1, 2.6, 1))
		k.part(arm, "Tuft", Kit.cone(0.0, 0.12, 0.35, 5), hair_dark, Vector3(0.12 * side, -0.55, -0.05), Vector3(0, 0, 20 * side))
		k.part(arm, "Hand", Kit.ball(0.17, 6), skin, Vector3(0, -1.55, 0.05), Vector3.ZERO, Vector3(1.1, 1.2, 0.8))
		arms.append(arm)

	var idle := k.anim("idle", 2.4, true)
	k.osc(idle, body, "position", Vector3(0, 0.03, 0))
	k.osc(idle, body, "rotation", Vector3(2, 0, 0))
	k.osc(idle, head, "rotation", Vector3(0, 12, 0), 1, 0.6)
	k.osc(idle, glow, "light_energy", 0.3, 3)
	k.osc(idle, ember, "scale", Vector3(0.2, 0.2, 0.2), 3)
	for i in 2:
		k.osc(idle, arms[i], "rotation", Vector3(4, 0, 0), 1, PI * i)

	var walk := k.anim("walk", 1.1, true)
	k.osc(walk, body, "position", Vector3(0, 0.06, 0), 2)
	k.osc(walk, body, "rotation", Vector3(0, 5, 3))
	k.osc(walk, glow, "light_energy", 0.3, 2)
	for i in 2:
		k.osc(walk, legs[i], "rotation", Vector3(25, 0, 0), 1, PI * i)
		k.osc(walk, arms[i], "rotation", Vector3(22, 0, 0), 1, PI * (1 - i))

	var attack := k.anim("attack", 0.9, false)
	k.keys(attack, body, "rotation", [[0.0, Vector3.ZERO], [0.35, Vector3(-8, 0, 0)], [0.55, Vector3(18, 0, 0)], [0.9, Vector3.ZERO]])
	k.keys(attack, body, "position", [[0.0, Vector3.ZERO], [0.35, Vector3(0, 0.05, -0.1)], [0.55, Vector3(0, -0.1, 0.25)], [0.9, Vector3.ZERO]])
	k.keys(attack, glow, "light_energy", [[0.0, 0.0], [0.35, 1.5], [0.9, 0.0]])
	for arm in arms:
		k.keys(attack, arm, "rotation", [[0.0, Vector3.ZERO], [0.35, Vector3(-160, 0, 0)], [0.55, Vector3(-45, 0, 0)], [0.9, Vector3.ZERO]])
	return k.save("%s/kapre.tscn" % OUT_DIR)


## Grey puffs drifting up from the cigar tip (CPU particles: cheap and supported
## everywhere on the Compatibility renderer). World-space so smoke trails behind.
func _smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.position = Vector3(0, 0, 0.31)
	p.amount = 14
	p.lifetime = 2.2
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 18.0
	p.gravity = Vector3(0, 0.35, 0)
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.25
	p.damping_min = 0.1
	p.damping_max = 0.2
	# Low-poly puffs rather than billboards: billboarded CPU particles draw idle
	# particles as black squares on the Compatibility renderer.
	var puff := Kit.ball(0.07, 6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	puff.material = m
	p.mesh = puff
	var size := Curve.new()
	size.max_value = 2.0  # default range is 0..1
	size.add_point(Vector2(0, 0.4))
	size.add_point(Vector2(1, 1.8))
	p.scale_amount_curve = size
	var fade := Gradient.new()
	fade.set_color(0, Color(0.75, 0.75, 0.75, 0.55))
	fade.set_color(1, Color(0.6, 0.6, 0.6, 0.0))
	p.color_ramp = fade
	return p


# --- Tiyanak: baby-sized, pale blue skin, oversized head, red eyes, crouched ---

func _tiyanak() -> Error:
	var k := Kit.new("Tiyanak", 0.62, 0.25)
	var skin := Kit.mat(Color(0.68, 0.78, 0.86), 0.7)
	var cloth := Kit.mat(Color(0.55, 0.53, 0.47))
	var socket := Kit.mat(Color(0.12, 0.1, 0.14))
	var eye := Kit.mat(Color(1.0, 0.08, 0.05), 0.4, 5.0)
	var fang := Kit.mat(Color(0.97, 0.96, 0.9), 0.4)

	var legs: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		# Crouched: thigh forward and level, shin straight down to the foot.
		var leg := k.pivot(k.root, "Leg%s" % _side(side), Vector3(0.09 * side, 0.17, 0), Vector3(0, 12 * side, 0))
		k.part(leg, "Thigh", Kit.capsule(0.05, 0.17), skin, Vector3(0, 0, 0.07), Vector3(90, 0, 0))
		k.part(leg, "Shin", Kit.capsule(0.04, 0.16), skin, Vector3(0, -0.07, 0.14))
		k.part(leg, "Foot", Kit.ball(0.045, 6), skin, Vector3(0, -0.15, 0.17), Vector3.ZERO, Vector3(1, 0.6, 1.4))
		legs.append(leg)

	var body := k.pivot(k.root, "Body", Vector3.ZERO)
	k.part(body, "Wrap", Kit.ball(0.13, 7), cloth, Vector3(0, 0.18, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
	k.part(body, "Torso", Kit.ball(0.13, 7), skin, Vector3(0, 0.28, 0.04), Vector3(25, 0, 0), Vector3(1, 1.1, 0.9))
	var head := k.pivot(body, "Head", Vector3(0, 0.43, 0.1), Vector3(-10, 0, 0))
	k.part(head, "Skull", Kit.ball(0.2, 9), skin, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.95, 1))
	for side: float in [-1.0, 1.0]:
		k.part(head, "Socket%s" % _side(side), Kit.ball(0.05, 6), socket, Vector3(0.075 * side, 0.02, 0.165))
		k.part(head, "Eye%s" % _side(side), Kit.ball(0.034, 6), eye, Vector3(0.075 * side, 0.02, 0.19))
		k.part(head, "Ear%s" % _side(side), Kit.ball(0.04, 5), skin, Vector3(0.19 * side, 0.0, 0.0), Vector3.ZERO, Vector3(0.5, 1, 0.8))
		k.part(head, "Fang%s" % _side(side), Kit.cone(0.0, 0.013, 0.045, 5), fang, Vector3(0.03 * side, -0.115, 0.17))
	k.part(head, "Mouth", Kit.box(Vector3(0.11, 0.025, 0.03)), socket, Vector3(0, -0.09, 0.175))

	var arms: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var arm := k.pivot(body, "Arm%s" % _side(side), Vector3(0.12 * side, 0.33, 0.06), Vector3(-35, 0, 10 * side))
		k.part(arm, "Limb", Kit.capsule(0.032, 0.2), skin, Vector3(0, -0.09, 0))
		k.part(arm, "Claw", Kit.ball(0.035, 6), skin, Vector3(0, -0.2, 0.01), Vector3.ZERO, Vector3(1, 0.7, 1.3))
		arms.append(arm)

	var idle := k.anim("idle", 1.4, true)
	k.osc(idle, body, "position", Vector3(0, 0.012, 0), 2)
	k.osc(idle, head, "rotation", Vector3(0, 10, 10))
	for i in 2:
		k.osc(idle, arms[i], "rotation", Vector3(8, 0, 0), 1, PI * i)

	var walk := k.anim("walk", 0.4, true)
	k.osc(walk, body, "position", Vector3(0, 0.035, 0), 2)
	k.osc(walk, body, "rotation", Vector3(0, 0, 8))
	k.osc(walk, head, "rotation", Vector3(6, 0, 0), 2)
	for i in 2:
		k.osc(walk, legs[i], "rotation", Vector3(30, 0, 0), 1, PI * i)
		k.osc(walk, arms[i], "rotation", Vector3(35, 0, 0), 1, PI * (1 - i))

	var attack := k.anim("attack", 0.55, false)
	k.keys(attack, body, "position", [[0.0, Vector3.ZERO], [0.15, Vector3(0, -0.05, -0.03)], [0.3, Vector3(0, 0.16, 0.3)], [0.55, Vector3.ZERO]])
	k.keys(attack, body, "rotation", [[0.0, Vector3.ZERO], [0.15, Vector3(10, 0, 0)], [0.3, Vector3(20, 0, 0)], [0.55, Vector3.ZERO]])
	k.keys(attack, head, "rotation", [[0.0, Vector3.ZERO], [0.3, Vector3(-20, 0, 0)], [0.55, Vector3.ZERO]])
	for arm in arms:
		k.keys(attack, arm, "rotation", [[0.0, Vector3.ZERO], [0.15, Vector3(30, 0, 0)], [0.3, Vector3(-70, 0, 0)], [0.55, Vector3.ZERO]])
	return k.save("%s/tiyanak.tscn" % OUT_DIR)


func _side(side: float) -> String:
	return "L" if side > 0.0 else "R"  # facing +Z, the left side is +X
