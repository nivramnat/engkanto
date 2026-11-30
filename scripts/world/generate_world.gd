extends SceneTree
## One-time tool: procedurally generates the 2 km terrain with Terrain3D and
## saves it to res://world/terrain_data/:
##  - heightmap shaped per biome,
##  - control map: each vertex blends its two strongest biomes' ground textures
##    (texture id == BiomeMap.Biome index, see tools/build_terrain_assets.gd),
##  - colour map: near-white with soft low-frequency brightness drift, which
##    breaks up texture repetition (the textures themselves carry the colour).
## Run headless to (re)generate:
##   godot_console --headless --script res://scripts/world/generate_world.gd
## The runtime scene just loads the saved data, so startup stays fast.

const DATA_DIR: String = "res://world/terrain_data"
const REGION_SIZE: int = 1024
const SPACING: float = 2.0  # metres per vertex -> 1024 * 2 = 2048 m world
## Terrain3D weights each texture by (blend + height)^k with k = 8 + 56 *
## blend_sharpness (0.05 in tools/build_terrain_assets.gd). Keep in sync.
const BLEND_EXPONENT: float = 10.8
const MEAN_TEXTURE_HEIGHT: float = 0.5  ## average albedo alpha of the ground textures

var _terrain: Terrain3D
var _frames: int = 0


func _initialize() -> void:
	_terrain = Terrain3D.new()
	_terrain.change_region_size(REGION_SIZE)
	_terrain.set_vertex_spacing(SPACING)
	_terrain.set_save_16_bit(false)
	root.add_child(_terrain)
	process_frame.connect(_on_frame)


func _on_frame() -> void:
	_frames += 1
	if _frames < 2:
		return  # let the Terrain3D node initialise

	print("Generating %dx%d heightmap (world %d m)..." % [REGION_SIZE, REGION_SIZE, int(REGION_SIZE * SPACING)])
	var height_img := Image.create(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF)
	var control_img := Image.create(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF)
	var color_img := Image.create(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RGBA8)

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.0038
	noise.fractal_octaves = 4

	var tint := FastNoiseLite.new()
	tint.seed = 4242
	tint.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	tint.frequency = 0.012
	tint.fractal_octaves = 3

	for pz in REGION_SIZE:
		var z: float = pz * SPACING
		for px in REGION_SIZE:
			var x: float = px * SPACING
			var w := BiomeMap.weights(x, z)
			var base: float = BiomeMap.blended_float(BiomeMap.BASE_HEIGHT, w)
			var amp: float = BiomeMap.blended_float(BiomeMap.HEIGHT_AMP, w)
			var n: float = noise.get_noise_2d(x, z)          # -1..1
			var h: float = base + n * amp + absf(n) * amp * 0.4  # ridged lift for hills
			height_img.set_pixel(px, pz, Color(h, 0.0, 0.0, 1.0))
			control_img.set_pixel(px, pz, Color(_control_value(w), 0.0, 0.0, 1.0))
			var bright: float = 0.95 + 0.05 * tint.get_noise_2d(x, z)
			color_img.set_pixel(px, pz, Color(bright, bright, bright, 0.5))  # alpha 0.5 = neutral roughness
		if pz % 128 == 0:
			print("  row %d / %d" % [pz, REGION_SIZE])

	print("Importing into Terrain3D...")
	# Import into a fresh in-memory terrain (don't set_data_directory first, or it
	# loads any existing data and import_images conflicts with it). Clear old files.
	_clear_dir(DATA_DIR)
	var data := _terrain.get_data()
	data.import_images([height_img, control_img, color_img], Vector3.ZERO, 0.0, 1.0)
	data.calc_height_range(true)
	print("regions: %d  height range: %s" % [data.get_region_count(), str(data.get_height_range())])

	data.save_directory(DATA_DIR)
	print("Saved to %s" % DATA_DIR)

	# Sanity: sample a point in each biome.
	for i in BiomeMap.COUNT:
		var c: Vector2 = BiomeMap.CENTERS[i]
		print("  %s center height = %.1f" % [BiomeMap.NAMES[i], data.get_height(Vector3(c.x, 0.0, c.y))])

	quit()


## Terrain3D control value for a vertex: the dominant biome's texture as base,
## the runner-up as overlay. The overlay's visible share rises smoothly from 0
## (runner-up under 20% of the pair) to 50% on the border; the stored blend is
## that share passed back through Terrain3D's (blend + height)^k weighting, so
## transitions are wide and soft instead of snapping where the dominant biome
## changes. Per-pixel texture heights break the mix into natural patches.
func _control_value(w: PackedFloat32Array) -> float:
	var first: int = 0
	var second: int = 1
	if w[second] > w[first]:
		first = 1
		second = 0
	for i in range(2, BiomeMap.COUNT):
		if w[i] > w[first]:
			second = first
			first = i
		elif w[i] > w[second]:
			second = i
	var total: float = w[first] + w[second]
	var ratio: float = w[second] / total if total > 0.0 else 0.0
	var share: float = clampf(0.5 * smoothstep(0.2, 0.5, ratio), 0.0001, 0.5)
	var q: float = pow(share / (1.0 - share), 1.0 / BLEND_EXPONENT)
	var stored: float = clampf((q * (1.0 + MEAN_TEXTURE_HEIGHT) - MEAN_TEXTURE_HEIGHT) / (1.0 + q), 0.0, 0.5)
	var blend: int = int(round(255.0 * stored))
	var bits: int = Terrain3DUtil.enc_base(first) | Terrain3DUtil.enc_overlay(second) | Terrain3DUtil.enc_blend(blend)
	return Terrain3DUtil.as_float(bits)


func _clear_dir(dir: String) -> void:
	var abs := ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(abs)
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".res"):
			d.remove(f)
