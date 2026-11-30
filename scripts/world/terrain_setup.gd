extends Node
## Configures a referenced Terrain3D node at runtime (kept separate so we don't
## override the GDExtension's own _ready): enables dynamic streaming collision +
## the ocean, and makes it follow the player. The ground textures and material
## are saved resources assigned in the scene (res://world/terrain_assets.tres,
## terrain_material.tres; rebuilt by res://tools/build_terrain_assets.gd).

const DATA_DIR: String = "res://world/terrain_data"

@export var terrain_path: NodePath


func _ready() -> void:
	call_deferred("_configure")


func _configure() -> void:
	var t: Terrain3D = get_node_or_null(terrain_path) as Terrain3D
	if t == null:
		return

	if t.get_data_directory() == "":
		t.set_data_directory(DATA_DIR)

	# The texture list itself is emptied at runtime (free_editor_textures) once
	# Terrain3D has packed it into GPU arrays, so check the packed array.
	if t.get_assets() == null or not t.get_assets().get_albedo_array_rid().is_valid():
		push_error("TerrainSetup: Terrain3D has no ground textures; the terrain will render as a checker. Assign res://world/terrain_assets.tres.")

	t.set_collision_mode(Terrain3DCollision.DYNAMIC_GAME)
	t.set_ocean_enabled(true)

	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		t.set_clipmap_target(player)
		t.set_collision_target(player)
