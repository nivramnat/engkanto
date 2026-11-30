extends SceneTree
## Dev tool: builds the Terrain3D texture list and material from the imported
## ground textures and saves them as resources the world scene references.
##   godot_console --headless --path . -s res://tools/build_terrain_assets.gd
## Run after tools/generate_ground_textures.gd + a headless --import.
##
## Anti-tiling: each biome texture has its own UV scale (so neighbouring
## textures never repeat in step), Terrain3D's per-texture detiling (random
## rotation/shift per tile cell), and the material's macro variation, which
## tints the ground by two large-scale noise layers.

const TEX_DIR: String = "res://assets/textures/terrain"
const ASSETS_PATH: String = "res://world/terrain_assets.tres"
const MATERIAL_PATH: String = "res://world/terrain_material.tres"

## Order must match BiomeMap.Biome (texture id == biome index).
const TEXTURES: Array[Dictionary] = [
	{"name": "lowland_grass", "uv_scale": 0.24, "normal_depth": 0.6},
	{"name": "forest_floor", "uv_scale": 0.21, "normal_depth": 0.9},
	{"name": "mystic_moss", "uv_scale": 0.22, "normal_depth": 0.6},
	{"name": "coast_sand", "uv_scale": 0.15, "normal_depth": 0.8},
]


func _initialize() -> void:
	var assets := Terrain3DAssets.new()
	for i in TEXTURES.size():
		var def: Dictionary = TEXTURES[i]
		var tex := Terrain3DTextureAsset.new()
		tex.name = def["name"]
		tex.id = i
		tex.albedo_texture = load("%s/%s_albedo_height.png" % [TEX_DIR, def["name"]])
		tex.normal_texture = load("%s/%s_normal_rough.png" % [TEX_DIR, def["name"]])
		tex.uv_scale = def["uv_scale"]
		tex.normal_depth = def["normal_depth"]
		tex.detiling_rotation = 0.25
		tex.detiling_shift = 0.35
		assets.set_texture_asset(i, tex)
	_save(assets, ASSETS_PATH)

	# Shader parameters are only stored once the material's shader exists, which
	# needs it attached to a Terrain3D in the tree.
	var terrain := Terrain3D.new()
	terrain.assets = assets  # with no textures Terrain3D turns on its checker view
	root.add_child(terrain)
	var mat := Terrain3DMaterial.new()
	terrain.material = mat
	await process_frame
	mat.world_background = Terrain3DMaterial.FLAT
	mat.auto_shader_enabled = false
	mat.macro_variation_enabled = true
	mat.show_checkered = false
	mat.set_shader_param("noise_texture", load("%s/macro_noise.png" % TEX_DIR))
	mat.set_shader_param("macro_variation1", Color(0.93, 0.92, 0.87))
	mat.set_shader_param("macro_variation2", Color(0.96, 0.98, 0.92))
	mat.set_shader_param("macro_variation_slope", 0.333)
	mat.set_shader_param("noise1_scale", 0.03)
	mat.set_shader_param("noise2_scale", 0.071)
	mat.set_shader_param("blend_sharpness", 0.05)  # low = wide, soft biome blends
	_save(mat, MATERIAL_PATH)
	quit()


func _save(res: Resource, path: String) -> void:
	var err: Error = ResourceSaver.save(res, path)
	print("%s -> %s" % [path, "OK" if err == OK else error_string(err)])
