@tool
extends EditorScenePostImport
## Post-import fixes for the player model (Quaternius Knight_Male.gltf).
##
## Runs only in the editor/CLI importer, never in the exported game. Set as the
## import script in Knight_Male.gltf.import.
##  - Loops the locomotion clips (Idle, Walk, Run) for the AnimationTree.
##  - Strips the jump height baked into "Jump": the clip lifts the body ~1.6
##    model units, which would double up with the CharacterBody3D's physics
##    jump. The body root is clamped to never rise above its starting height
##    (crouch dips are kept) and the feet IK targets get the same offset, so
##    mid-air the torso stays at capsule height and the legs tuck up.

const LOOPED: Array[String] = ["Idle", "Walk", "Run"]
const JUMP: String = "Jump"
const SKELETON_PATH: String = "CharacterArmature/Skeleton3D:"
const LIFTED_BONES: Array[String] = ["Body_2", "Foot.L", "Foot.R"]
const ROOT_BONE: String = "Body_2"


func _post_import(scene: Node) -> Object:
	var player: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	if player == null:
		push_error("player_model_import: no AnimationPlayer in %s" % get_source_file())
		return scene
	for clip_name in LOOPED:
		if player.has_animation(clip_name):
			player.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	if player.has_animation(JUMP):
		_remove_jump_lift(player.get_animation(JUMP))
	return scene


func _remove_jump_lift(anim: Animation) -> void:
	var root_track: int = anim.find_track(NodePath(SKELETON_PATH + ROOT_BONE), Animation.TYPE_POSITION_3D)
	if root_track < 0:
		push_error("player_model_import: Jump has no %s position track" % ROOT_BONE)
		return
	# All lifted bones share the root "Bone" parent, so one lift curve in that
	# space applies to each. Sample it before editing any keys.
	var start_pos: Vector3 = anim.position_track_interpolate(root_track, 0.0)
	var up: Vector3 = _lift_direction(anim, root_track, start_pos)
	var edits: Array[Dictionary] = []
	for bone in LIFTED_BONES:
		var track: int = anim.find_track(NodePath(SKELETON_PATH + bone), Animation.TYPE_POSITION_3D)
		if track < 0:
			continue
		for k in anim.track_get_key_count(track):
			var t: float = anim.track_get_key_time(track, k)
			var rise: float = (anim.position_track_interpolate(root_track, t) - start_pos).dot(up)
			var pos: Vector3 = anim.track_get_key_value(track, k)
			edits.append({"track": track, "key": k, "value": pos - up * maxf(rise, 0.0)})
	for e in edits:
		anim.track_set_key_value(e["track"], e["key"], e["value"])


## Unit axis (with sign) along which the body root travels furthest upward,
## i.e. the model's up axis in the root bone's space (Y or Z from Blender).
func _lift_direction(anim: Animation, track: int, start_pos: Vector3) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	for k in anim.track_get_key_count(track):
		var d: Vector3 = (anim.track_get_key_value(track, k) as Vector3) - start_pos
		if d.length() > best.length():
			best = d
	var axis: int = best.abs().max_axis_index()
	var dir: Vector3 = Vector3.ZERO
	dir[axis] = signf(best[axis])
	return dir
