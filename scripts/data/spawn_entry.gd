class_name SpawnEntry
extends Resource
## One row of the wild spawn table (see SpawnConfig): which creature, how rare
## it is, and where it lives. The creature's own spawn_time (day/night) still
## applies on top of this.

enum Rarity { COMMON, UNCOMMON, RARE }

@export var creature: Creature
@export var rarity: Rarity = Rarity.COMMON
## Biomes it can appear in at all.
@export_flags("Baryo Lowlands", "Bundok Forest", "Mystic Woods", "Sandy Coast") var biomes: int = 15
## Biomes it belongs to; its weight there is multiplied by SpawnConfig.home_bonus.
@export_flags("Baryo Lowlands", "Bundok Forest", "Mystic Woods", "Sandy Coast") var home_biomes: int = 0
