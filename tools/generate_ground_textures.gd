extends SceneTree
## Dev tool: procedurally paints the four seamless terrain ground textures and
## the macro-variation noise into res://assets/textures/terrain/.
##   godot_console --headless --path . -s res://tools/generate_ground_textures.gd
## Then run `godot_console --headless --path . --import` and
## res://tools/build_terrain_assets.gd to (re)build the Terrain3D resources.
##
## Terrain3D packing: albedo RGB + height in alpha, normal RGB (OpenGL, Y+) +
## roughness in alpha. All textures share one size so they fit the texture
## array. Deterministic (fixed seeds), so reruns give the same images.

const OUT_DIR: String = "res://assets/textures/terrain"
const SIZE: int = 512
const MACRO_SIZE: int = 256
const NORMAL_STRENGTH: float = 6.0

## Order must match BiomeMap.Biome (texture id == biome index).
const BIOMES: Array[String] = ["lowland_grass", "forest_floor", "mystic_moss", "coast_sand"]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for i in BIOMES.size():
		print("Painting %s..." % BIOMES[i])
		var layers: Dictionary = _paint(i)
		_save_pair(BIOMES[i], layers["albedo"], layers["height"], layers["rough"])
	_save_macro_noise()
	print("Done: %s" % OUT_DIR)
	quit()


# --- noise helpers -----------------------------------------------------------
# Truly periodic noise (the lattice wraps every `cells` cells across the
# texture), so tiles join with no seams and no mirrored blending artefacts.
# Every helper returns an Image (FORMAT_RF) with values normalised to 0..1.

## Fractal gradient (Perlin-style) noise; `cells` = features across the tile.
func _noise(seed_value: int, cells: int, octaves: int = 3) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedFloat32Array()
	out.resize(SIZE * SIZE)
	var amp: float = 1.0
	var period: int = cells
	for o in octaves:
		var grads := PackedVector2Array()
		grads.resize(period * period)
		for i in grads.size():
			grads[i] = Vector2.from_angle(rng.randf() * TAU)
		var scale: float = float(period) / SIZE
		for y in SIZE:
			var fy: float = y * scale
			var y0: int = int(fy)
			var ty: float = fy - y0
			var sy: float = ty * ty * ty * (ty * (ty * 6.0 - 15.0) + 10.0)
			var r0: int = (y0 % period) * period
			var r1: int = ((y0 + 1) % period) * period
			for x in SIZE:
				var fx: float = x * scale
				var x0: int = int(fx)
				var tx: float = fx - x0
				var sx: float = tx * tx * tx * (tx * (tx * 6.0 - 15.0) + 10.0)
				var c0: int = x0 % period
				var c1: int = (x0 + 1) % period
				var a: float = grads[r0 + c0].dot(Vector2(tx, ty))
				var b: float = grads[r0 + c1].dot(Vector2(tx - 1.0, ty))
				var c: float = grads[r1 + c0].dot(Vector2(tx, ty - 1.0))
				var d: float = grads[r1 + c1].dot(Vector2(tx - 1.0, ty - 1.0))
				out[y * SIZE + x] += lerpf(lerpf(a, b, sx), lerpf(c, d, sx), sy) * amp
		amp *= 0.5
		period *= 2
	return _to_image(out)


## Worley cells: distance to the nearest feature point (0 at centres) and that
## cell's random value, both wrapping. Returns [distance_image, value_image].
func _cells(seed_value: int, cells: int) -> Array[Image]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pts := PackedVector2Array()
	var vals := PackedFloat32Array()
	pts.resize(cells * cells)
	vals.resize(cells * cells)
	for i in pts.size():
		pts[i] = Vector2(rng.randf(), rng.randf())
		vals[i] = rng.randf()
	var dist := PackedFloat32Array()
	var value := PackedFloat32Array()
	dist.resize(SIZE * SIZE)
	value.resize(SIZE * SIZE)
	var scale: float = float(cells) / SIZE
	for y in SIZE:
		for x in SIZE:
			var f := Vector2(x * scale, y * scale)
			var cx: int = int(f.x)
			var cy: int = int(f.y)
			var best: float = 9.0
			var best_val: float = 0.0
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var gx: int = cx + ox
					var gy: int = cy + oy
					var idx: int = posmod(gy, cells) * cells + posmod(gx, cells)
					var d: float = f.distance_to(Vector2(gx, gy) + pts[idx])
					if d < best:
						best = d
						best_val = vals[idx]
			dist[y * SIZE + x] = best
			value[y * SIZE + x] = best_val
	return [_to_image(dist), _to_image(value, false)]


func _to_image(data: PackedFloat32Array, normalise: bool = true) -> Image:
	var lo: float = 0.0
	var hi: float = 1.0
	if normalise:
		lo = INF
		hi = -INF
		for v in data:
			lo = minf(lo, v)
			hi = maxf(hi, v)
	var span: float = maxf(hi - lo, 0.00001)
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 4)
	for i in data.size():
		bytes.encode_float(i * 4, (data[i] - lo) / span)
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, bytes)


func _v(img: Image, x: int, y: int) -> float:
	return img.get_pixel(x, y).r


# --- per-biome painters ------------------------------------------------------
# Each returns albedo colour, height (0..1) and roughness (0..1) per pixel.

func _paint(biome: int) -> Dictionary:
	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var height := PackedFloat32Array()
	height.resize(SIZE * SIZE)
	var rough := PackedFloat32Array()
	rough.resize(SIZE * SIZE)
	var s: int = biome * 100
	var patches := _noise(s + 1, 3, 4)   # few large blobs, kept low-contrast
	var detail := _noise(s + 2, 12, 3)
	var grain := _noise(s + 3, 64, 2)
	var leaves: Array[Image] = _cells(s + 4, 24)
	var cell_dist: Image = leaves[0]
	var cells: Image = leaves[1]
	var warp := _noise(s + 5, 4, 2)

	for y in SIZE:
		for x in SIZE:
			var p: float = _v(patches, x, y)
			var d: float = _v(detail, x, y)
			var g: float = _v(grain, x, y)
			var c: Color
			var h: float
			var r: float
			match biome:
				0:  # Baryo Lowlands: grass with worn dirt patches
					c = Color(0.30, 0.42, 0.15).lerp(Color(0.52, 0.62, 0.26), d)
					var dirt: float = smoothstep(0.6, 0.85, p) * smoothstep(0.3, 0.6, d)
					c = c.lerp(Color(0.52, 0.42, 0.27), dirt * 0.6)
					h = 0.55 * d + 0.35 * g - dirt * 0.25 + 0.15
					r = lerpf(0.85, 0.95, dirt)
				1:  # Bundok Forest: dark soil, moss and leaf litter
					c = Color(0.27, 0.21, 0.13).lerp(Color(0.22, 0.34, 0.15), 0.35 + 0.4 * smoothstep(0.3, 0.7, p))
					var leaf: float = 1.0 - smoothstep(0.2, 0.6, _v(cell_dist, x, y))
					var leaf_col: Color = Color(0.45, 0.28, 0.13).lerp(Color(0.56, 0.42, 0.18), _v(cells, x, y))
					c = c.lerp(leaf_col, leaf * smoothstep(0.35, 0.6, d))
					h = 0.3 + 0.3 * d + 0.25 * leaf + 0.15 * g
					r = 0.9
				2:  # Mystic Woods: violet moss with pale spore speckles
					c = Color(0.44, 0.31, 0.58).lerp(Color(0.33, 0.50, 0.36), 0.15 + 0.6 * smoothstep(0.3, 0.7, p))
					c = c.lerp(Color(0.58, 0.44, 0.72), smoothstep(0.45, 0.8, d) * 0.6)
					var spore: float = smoothstep(0.86, 0.95, g) * smoothstep(0.5, 0.7, d)
					c = c.lerp(Color(0.78, 0.74, 0.92), spore)
					h = 0.6 * d + 0.25 * g + 0.15 * p
					r = lerpf(0.8, 0.55, spore)
				_:  # Sandy Coast: fine sand with wind ripples
					# Whole number of ripple periods per tile keeps it seamless.
					var ripple: float = 0.5 + 0.5 * sin((float(y) / SIZE + _v(warp, x, y) * 0.12) * TAU * 14.0)
					c = Color(0.78, 0.70, 0.52).lerp(Color(0.90, 0.83, 0.65), 0.75 * d + 0.25 * ripple)
					c = c.lerp(Color(0.64, 0.57, 0.42), smoothstep(0.6, 0.9, p) * 0.35)
					h = 0.35 + 0.12 * ripple + 0.3 * d + 0.15 * g  # shallow ripples so blends stay soft
					r = 0.95
			c = c * lerpf(0.88, 1.08, g)  # fine grain so no flat areas
			albedo.set_pixel(x, y, c)
			height[y * SIZE + x] = clampf(h, 0.0, 1.0)
			rough[y * SIZE + x] = r
	return {"albedo": albedo, "height": height, "rough": rough}


# --- packing and saving ------------------------------------------------------

func _save_pair(base: String, albedo: Image, height: PackedFloat32Array, rough: PackedFloat32Array) -> void:
	var ah := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var nr := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var c: Color = albedo.get_pixel(x, y)
			c.a = height[y * SIZE + x]
			ah.set_pixel(x, y, c)
			# Central differences with wrap-around keep the normal map seamless.
			var dx: float = height[y * SIZE + (x + 1) % SIZE] - height[y * SIZE + (x - 1 + SIZE) % SIZE]
			var dy: float = height[((y + 1) % SIZE) * SIZE + x] - height[((y - 1 + SIZE) % SIZE) * SIZE + x]
			var n := Vector3(-dx * NORMAL_STRENGTH, dy * NORMAL_STRENGTH, 1.0).normalized()
			nr.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, rough[y * SIZE + x]))
	ah.save_png("%s/%s_albedo_height.png" % [OUT_DIR, base])
	nr.save_png("%s/%s_normal_rough.png" % [OUT_DIR, base])


## Soft greyscale noise the Terrain3D material uses for macro variation
## (large-scale brightness/colour drift that hides texture repetition).
func _save_macro_noise() -> void:
	var img: Image = _noise(777, 4, 5)
	img.convert(Image.FORMAT_RGB8)
	img.resize(MACRO_SIZE, MACRO_SIZE, Image.INTERPOLATE_CUBIC)
	img.save_png("%s/macro_noise.png" % OUT_DIR)
