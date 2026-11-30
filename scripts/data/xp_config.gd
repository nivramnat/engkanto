class_name XpConfig
extends Resource
## Every tunable for XP and leveling, in one resource
## (res://data/progression/xp_config.tres) so it can be tweaked in the inspector.
##
## Curve: reaching level L takes curve_scale * L^curve_exponent total XP. An
## exponent of 3 is a "medium" curve: Lv 5->6 takes 91 XP, Lv 10->11 takes 331,
## Lv 20->21 takes 1261, so early levels come quickly and later ones slow down.
##
## Reward for defeating a wild creature:
##   base_xp * wild level * rarity multiplier / level_divisor
## Binding it gives catch_factor of that. The reward is split between the
## creatures that fought.

const DEFAULT_PATH: String = "res://data/progression/xp_config.tres"

static var _default: XpConfig

@export_group("Curve")
@export_range(2, 100) var max_level: int = 50
@export var curve_scale: float = 1.0
@export var curve_exponent: float = 3.0  ## 3 = medium; lower is faster, higher is slower

@export_group("Rewards")
@export var base_xp: float = 50.0
@export var level_divisor: float = 5.0
@export var common_multiplier: float = 1.0
@export var uncommon_multiplier: float = 1.5
@export var rare_multiplier: float = 2.5
@export_range(0.0, 1.0) var catch_factor: float = 0.5  ## binding gives this share of the defeat reward

@export_group("Level Up")
## Stat gained per level, as a fraction of the species' base stat (so a Kapre
## with 85 base HP gains HP faster than a Duwende with 45).
@export var hp_growth: float = 0.06
@export var attack_growth: float = 0.05
@export var defense_growth: float = 0.05
@export var speed_growth: float = 0.03
@export_range(0.0, 0.5) var growth_variation: float = 0.2  ## each gain is randomised by +/- this fraction
@export_range(0.0, 1.0) var heal_fraction: float = 0.1  ## share of max HP restored on level up


## The project's XP config (loaded once).
static func get_default() -> XpConfig:
	if _default == null:
		_default = load(DEFAULT_PATH) as XpConfig
		if _default == null:
			push_warning("XpConfig: %s missing, using defaults" % DEFAULT_PATH)
			_default = XpConfig.new()
	return _default


## Total XP a creature has on reaching `level` (0 at level 1).
func total_xp_for(level: int) -> int:
	if level <= 1:
		return 0
	return int(round(curve_scale * pow(float(level), curve_exponent)))


func rarity_multiplier(rarity: SpawnEntry.Rarity) -> float:
	return [common_multiplier, uncommon_multiplier, rare_multiplier][rarity]


## XP for beating (or, if `caught`, binding) `wild`, before splitting.
func reward(wild: CreatureInstance, caught: bool) -> int:
	var xp: float = base_xp * wild.level * rarity_multiplier(wild.rarity) / maxf(level_divisor, 0.01)
	if caught:
		xp *= catch_factor
	return maxi(1, int(round(xp)))


## One level's gain for a stat with this base value and growth rate (at least 1).
func roll_gain(base_stat: int, growth: float) -> int:
	var v: float = randf_range(1.0 - growth_variation, 1.0 + growth_variation)
	return maxi(1, int(round(base_stat * growth * v)))
