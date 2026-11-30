class_name SpawnConfig
extends Resource
## Every tunable for wild creature spawning, in one resource
## (res://data/spawn/spawn_config.tres) so it can be tweaked in the inspector.
##
## Creatures spawn in a ring around the player (outside the camera view when
## possible), and despawn once they are far behind, so a few are always nearby.

@export_group("Ring")
@export var ring_min: float = 15.0          ## closest spawn distance from the player (m)
@export var ring_max: float = 40.0          ## farthest spawn distance (m); keep under ~60 (terrain collision)
@export var despawn_distance: float = 60.0  ## creatures farther than this are removed

@export_group("Timing")
@export var respawn_delay: float = 3.0  ## wait after a creature is caught, defeated or despawned (s)
@export var fill_interval: float = 0.5  ## gap between spawns while topping up (s)

@export_group("Max Alive (by the player's biome)")
## Creatures kept within ring_max of the player; ones drifting out toward
## despawn_distance stop counting, so new ones keep spawning nearby.
@export var max_lowlands: int = 5
@export var max_forest: int = 5
@export var max_mystic: int = 5
@export var max_coast: int = 4
@export var max_total: int = 9  ## hard cap including the far ones (performance)

@export_group("Wild Levels (by the spawn point's biome)")
## Inclusive (min, max) level range for creatures spawned in each biome.
@export var lowlands_levels: Vector2i = Vector2i(2, 6)
@export var forest_levels: Vector2i = Vector2i(8, 14)
@export var mystic_levels: Vector2i = Vector2i(12, 18)
@export var coast_levels: Vector2i = Vector2i(5, 10)

@export_group("Rarity")
@export var common_weight: float = 60.0
@export var uncommon_weight: float = 25.0
@export var rare_weight: float = 10.0
@export var home_bonus: float = 3.0  ## weight multiplier inside an entry's home biomes
@export var table: Array[SpawnEntry] = []


## Max creatures alive for a BiomeMap.Biome.
func max_alive(biome: int) -> int:
	return [max_lowlands, max_forest, max_mystic, max_coast][biome]


## Level range for a BiomeMap.Biome, as (min, max).
func level_range(biome: int) -> Vector2i:
	return [lowlands_levels, forest_levels, mystic_levels, coast_levels][biome]


## A random level for a creature spawning in `biome`.
func roll_level(biome: int) -> int:
	var r: Vector2i = level_range(biome)
	return randi_range(mini(r.x, r.y), maxi(r.x, r.y))


func rarity_weight(rarity: SpawnEntry.Rarity) -> float:
	return [common_weight, uncommon_weight, rare_weight][rarity]


## Pick a table entry for a spot in `biome`, honouring day/night; null if none fit.
func pick(biome: int) -> SpawnEntry:
	var options: Array[SpawnEntry] = []
	var weights: Array[float] = []
	var total: float = 0.0
	for e in table:
		if e == null or e.creature == null or not (e.biomes & (1 << biome)):
			continue
		if not TimeOfDay.allows_spawn(e.creature.spawn_time):
			continue
		var w: float = rarity_weight(e.rarity) * (home_bonus if e.home_biomes & (1 << biome) else 1.0)
		if w <= 0.0:
			continue
		options.append(e)
		weights.append(w)
		total += w
	var r: float = randf() * total
	for i in options.size():
		r -= weights[i]
		if r <= 0.0:
			return options[i]
	return options.back() if not options.is_empty() else null
