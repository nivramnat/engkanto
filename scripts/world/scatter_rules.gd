class_name ScatterRules
extends RefCounted
## Where trees and bushes grow. Deterministic, so the same spot always gets the
## same scenery when a chunk streams back in.
##
## Each biome has a cluster noise field: noise above a biome's threshold band
## is a grove or stand, below it is open ground with only the odd lone tree.
## The chance per candidate cell blends the biomes by weight, dips where no
## biome dominates (edge fade), and drops to zero on footpaths and in the open
## areas kept around spawn zones and buildings (anything in "scatter_clear").

const B := BiomeMap.Biome

const GLTF: String = "res://assets/models/nature/glTF/"

## What grows, per biome: {scene, trunk collision radius (0 = none), min/max
## scale}; repeat an entry to weight it. Coast palms are built by
## tools/build_palm_tree.gd (the nature pack has none).
const TREES := {
	B.LOWLANDS: [
		{"scene": preload(GLTF + "CommonTree_1.gltf"), "trunk": 0.4, "scale": Vector2(0.8, 1.2)},
		{"scene": preload(GLTF + "CommonTree_3.gltf"), "trunk": 0.4, "scale": Vector2(0.8, 1.15)},
		{"scene": preload(GLTF + "CommonTree_5.gltf"), "trunk": 0.4, "scale": Vector2(0.85, 1.25)},
	],
	B.FOREST: [
		{"scene": preload(GLTF + "Pine_1.gltf"), "trunk": 0.35, "scale": Vector2(0.9, 1.4)},
		{"scene": preload(GLTF + "Pine_3.gltf"), "trunk": 0.35, "scale": Vector2(0.9, 1.5)},
	],
	B.MYSTIC: [
		{"scene": preload(GLTF + "TwistedTree_1.gltf"), "trunk": 0.5, "scale": Vector2(0.4, 0.6)},
		{"scene": preload(GLTF + "TwistedTree_3.gltf"), "trunk": 0.5, "scale": Vector2(0.45, 0.65)},
		{"scene": preload(GLTF + "TwistedTree_5.gltf"), "trunk": 0.5, "scale": Vector2(0.45, 0.7)},
	],
	B.COAST: [
		{"scene": preload("res://scenes/world/props/palm_tree.tscn"), "trunk": 0.22, "scale": Vector2(0.8, 1.2)},
		{"scene": preload("res://scenes/world/props/palm_tree.tscn"), "trunk": 0.22, "scale": Vector2(0.8, 1.2)},
		{"scene": preload(GLTF + "Rock_Medium_1.gltf"), "trunk": 0.9, "scale": Vector2(0.5, 0.9)},
	],
}
const BUSHES := {
	B.LOWLANDS: [
		{"scene": preload(GLTF + "Bush_Common.gltf"), "scale": Vector2(0.7, 1.2)},
		{"scene": preload(GLTF + "Bush_Common_Flowers.gltf"), "scale": Vector2(0.7, 1.1)},
	],
	B.FOREST: [
		{"scene": preload(GLTF + "Fern_1.gltf"), "scale": Vector2(0.22, 0.35)},
		{"scene": preload(GLTF + "Bush_Common.gltf"), "scale": Vector2(0.8, 1.3)},
		{"scene": preload(GLTF + "Mushroom_Common.gltf"), "scale": Vector2(1.0, 1.6)},
	],
	B.MYSTIC: [
		{"scene": preload(GLTF + "Plant_7_Big.gltf"), "scale": Vector2(1.0, 1.8)},
		{"scene": preload(GLTF + "Mushroom_Laetiporus.gltf"), "scale": Vector2(0.8, 1.4)},
		{"scene": preload(GLTF + "Fern_1.gltf"), "scale": Vector2(0.2, 0.3)},
	],
	B.COAST: [
		{"scene": preload(GLTF + "Plant_1.gltf"), "scale": Vector2(0.7, 1.2)},
		{"scene": preload(GLTF + "Bush_Common.gltf"), "scale": Vector2(0.5, 0.8)},
	],
}
const GRASS := {
	B.LOWLANDS: preload(GLTF + "Grass_Common_Short.gltf"),
	B.FOREST: preload(GLTF + "Grass_Wispy_Tall.gltf"),
	B.MYSTIC: preload(GLTF + "Grass_Wispy_Short.gltf"),
	B.COAST: preload(GLTF + "Grass_Common_Short.gltf"),
}
const GRASS_PER_CHUNK := {B.LOWLANDS: 72, B.FOREST: 45, B.MYSTIC: 45, B.COAST: 12}
## Per biome, indexed by BiomeMap.Biome: LOWLANDS, FOREST, MYSTIC, COAST.
## Cluster feature size in metres (noise wavelength).
const CLUSTER_SIZE: Array[float] = [55.0, 110.0, 75.0, 45.0]
## Noise band mapped to cluster cover 0..1 (simplex fbm is roughly -0.7..0.7):
## lowlands only have groves on the highest bumps, forest covers most ground.
const COVER_LO: Array[float] = [0.18, -0.3, -0.22, 0.28]
const COVER_HI: Array[float] = [0.38, 0.02, 0.08, 0.45]
## Tree chance per cell inside a cluster, and on open ground.
const TREE_PEAK: Array[float] = [0.38, 0.42, 0.21, 0.22]
const TREE_OPEN: Array[float] = [0.004, 0.03, 0.025, 0.004]
## Bush chance per cell; bushes spill a little past the cluster edge.
const BUSH_PEAK: Array[float] = [0.14, 0.22, 0.26, 0.07]
const BUSH_OPEN: Array[float] = [0.01, 0.05, 0.06, 0.02]
const BUSH_SPILL: float = 0.15

## Where no biome dominates, density falls to this fraction (ecotone thinning).
const EDGE_MIN: float = 0.45
## Footpaths: fully clear within PATH_CLEAR metres, back to normal by PATH_SOFT.
const PATH_CLEAR: float = 3.0
const PATH_SOFT: float = 7.0
const PATH_PIECES: int = 32
## Open areas fade back to full density by this multiple of their radius.
const CLEAR_SOFT: float = 1.8

var _noise: Array[FastNoiseLite] = []
var _paths: Array[PackedVector2Array] = []
var _clear: Array[Vector3] = []  # x, z, radius


func _init() -> void:
	for i in BiomeMap.COUNT:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = 9001 + i * 31
		n.frequency = 1.0 / CLUSTER_SIZE[i]
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 3
		_noise.append(n)
	# Winding footpaths linking the biome hearts (lowlands is the hub).
	var c: Array[Vector2] = BiomeMap.CENTERS
	for link: Vector2i in [Vector2i(B.LOWLANDS, B.FOREST), Vector2i(B.LOWLANDS, B.MYSTIC),
			Vector2i(B.LOWLANDS, B.COAST), Vector2i(B.FOREST, B.MYSTIC)]:
		_paths.append(_wind(c[link.x], c[link.y], link.x * 7 + link.y))


## Refresh the open areas from nodes in the "scatter_clear" group (each may
## export clear_radius; default 6 m).
func set_clear_zones(nodes: Array[Node]) -> void:
	_clear.clear()
	for n in nodes:
		var p: Vector3 = (n as Node3D).global_position
		var r: Variant = n.get("clear_radius")
		_clear.append(Vector3(p.x, p.z, float(r) if r != null else 6.0))


## Path segments (as [a, b] pairs) that pass within `margin` of a rectangle,
## so per-cell checks only test the few that matter.
func paths_near(rect: Rect2, margin: float) -> PackedVector2Array:
	var grown: Rect2 = rect.grow(margin)
	var out := PackedVector2Array()
	for path in _paths:
		for i in path.size() - 1:
			var seg := Rect2(path[i], Vector2.ZERO).expand(path[i + 1])
			if seg.grow(1.0).intersects(grown):
				out.append(path[i])
				out.append(path[i + 1])
	return out


## Chance that a cell at (x, z) holds a tree (x) or a bush (y).
## `w` = BiomeMap.weights(x, z); `segments` from paths_near().
func density(x: float, z: float, w: PackedFloat32Array, segments: PackedVector2Array) -> Vector2:
	var tree: float = 0.0
	var bush: float = 0.0
	var w_max: float = 0.0
	for i in BiomeMap.COUNT:
		if w[i] < 0.02:
			continue
		w_max = maxf(w_max, w[i])
		var n: float = _noise[i].get_noise_2d(x, z)
		var cover: float = smoothstep(COVER_LO[i], COVER_HI[i], n)
		var fringe: float = smoothstep(COVER_LO[i] - BUSH_SPILL, COVER_HI[i], n)
		tree += w[i] * lerpf(TREE_OPEN[i], TREE_PEAK[i], cover)
		bush += w[i] * lerpf(BUSH_OPEN[i], BUSH_PEAK[i], fringe)
	var keep: float = lerpf(EDGE_MIN, 1.0, smoothstep(0.45, 0.85, w_max))
	keep *= _path_factor(Vector2(x, z), segments) * _clear_factor(x, z)
	return Vector2(tree, bush) * keep


func _path_factor(p: Vector2, segments: PackedVector2Array) -> float:
	var best: float = INF
	for i in range(0, segments.size(), 2):
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, segments[i], segments[i + 1])
		best = minf(best, p.distance_to(q))
	return smoothstep(PATH_CLEAR, PATH_SOFT, best)


func _clear_factor(x: float, z: float) -> float:
	var f: float = 1.0
	for c in _clear:
		var d: float = Vector2(x, z).distance_to(Vector2(c.x, c.y))
		f *= smoothstep(c.z, c.z * CLEAR_SOFT, d)
	return f


## A gently meandering polyline from a to b.
func _wind(a: Vector2, b: Vector2, seed_value: int) -> PackedVector2Array:
	var side: Vector2 = (b - a).orthogonal().normalized()
	var pts := PackedVector2Array()
	for i in PATH_PIECES + 1:
		var t: float = float(i) / PATH_PIECES
		var sway: float = sin(t * PI)  # paths start and end on their anchors
		var offset: float = (sin(t * 9.0 + seed_value) * 35.0 + sin(t * 23.0 + seed_value * 2.0) * 10.0) * sway
		pts.append(a.lerp(b, t) + side * offset)
	return pts
