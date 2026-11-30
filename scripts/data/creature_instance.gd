class_name CreatureInstance
extends Resource
## A creature in play: wraps shared Creature data with this creature's own
## level, XP, stats, known moves and current HP. The Creature resource itself
## stays read-only shared data.
##
## Stats start at the species' base stats and grow on every level up by a
## randomised amount (see XpConfig), so two creatures of the same level differ
## a little.

const MAX_MOVES: int = 4

@export var data: Creature
@export var level: int = 1
@export var xp: int = 0  ## total XP earned; XpConfig.total_xp_for(level) at the start of a level
@export var current_hp: int = 0
@export var moves: Array[Move] = []
@export var stat_hp: int = 1
@export var stat_attack: int = 1
@export var stat_defense: int = 1
@export var stat_speed: int = 1

## Wild creatures only: how rare its spawn was, which scales the XP it gives. Not saved.
var rarity: SpawnEntry.Rarity = SpawnEntry.Rarity.COMMON


## A new creature at `p_level`, with stats grown from level 1, XP at the start
## of that level and the most recent moves it would have learned by then.
static func create(p_data: Creature, p_level: int) -> CreatureInstance:
	var cfg: XpConfig = XpConfig.get_default()
	var inst := CreatureInstance.new()
	inst.data = p_data
	inst.level = clampi(p_level, 1, cfg.max_level)
	inst.stat_hp = p_data.hp
	inst.stat_attack = p_data.attack
	inst.stat_defense = p_data.defense
	inst.stat_speed = p_data.speed
	for i in inst.level - 1:
		inst._grow(cfg)
	inst.xp = cfg.total_xp_for(inst.level)
	inst.moves = default_moves(p_data, inst.level)
	inst.current_hp = inst.max_hp()
	return inst


## Moves a creature of this species knows at `p_level`: its starting moves plus
## every learnable move up to that level, keeping the newest MAX_MOVES.
static func default_moves(p_data: Creature, p_level: int) -> Array[Move]:
	var out: Array[Move] = []
	for m in p_data.moves:
		if m != null and not m in out:
			out.append(m)
	for lm in _learnset(p_data):
		if lm.level <= p_level and not lm.move in out:
			out.append(lm.move)
	return out.slice(maxi(0, out.size() - MAX_MOVES))


static func _learnset(p_data: Creature) -> Array[LearnableMove]:
	var list: Array[LearnableMove] = p_data.learnable_moves.filter(
		func(lm: LearnableMove) -> bool: return lm != null and lm.move != null)
	list.sort_custom(func(a: LearnableMove, b: LearnableMove) -> bool: return a.level < b.level)
	return list


func max_hp() -> int:
	return stat_hp


func attack() -> int:
	return stat_attack


func defense() -> int:
	return stat_defense


func speed() -> int:
	return stat_speed


func is_fainted() -> bool:
	return current_hp <= 0


func take_damage(amount: int) -> void:
	current_hp = clampi(current_hp - amount, 0, max_hp())


func full_heal() -> void:
	current_hp = max_hp()


func display_name() -> String:
	return data.name if data != null else "???"


# --- XP and leveling ---

func is_max_level() -> bool:
	return level >= XpConfig.get_default().max_level


## Progress through the current level as (xp into it, xp the level spans).
## A max-level creature reads as a full bar.
func xp_progress() -> Vector2i:
	if is_max_level():
		return Vector2i(1, 1)
	var cfg: XpConfig = XpConfig.get_default()
	var start: int = cfg.total_xp_for(level)
	return Vector2i(xp - start, cfg.total_xp_for(level + 1) - start)


## Add XP; call level_up() while can_level_up() to apply the levels it earns.
func add_xp(amount: int) -> void:
	xp += maxi(0, amount)
	if is_max_level():
		xp = XpConfig.get_default().total_xp_for(level)


func can_level_up() -> bool:
	return not is_max_level() and xp >= XpConfig.get_default().total_xp_for(level + 1)


## Go up one level: grow stats, restore a little HP. Returns the stat gains
## ("hp", "attack", "defense", "speed"), "healed" and "new_moves" (moves this
## level teaches that it doesn't know yet; the caller decides how to learn them).
func level_up() -> Dictionary:
	var cfg: XpConfig = XpConfig.get_default()
	level += 1
	var gains: Dictionary = _grow(cfg)
	var heal: int = maxi(1, int(round(max_hp() * cfg.heal_fraction)))
	current_hp = clampi(current_hp + gains["hp"] + heal, 0, max_hp())
	gains["healed"] = heal
	var new_moves: Array[Move] = []
	for lm in _learnset(data):
		if lm.level == level and not knows(lm.move):
			new_moves.append(lm.move)
	gains["new_moves"] = new_moves
	return gains


func knows(move: Move) -> bool:
	return moves.any(func(m: Move) -> bool: return m == move or (m != null and m.resource_path == move.resource_path))


## Learn `move` into a free slot. False if it's already known or all 4 are taken.
func learn_move(move: Move) -> bool:
	if move == null or knows(move) or moves.size() >= MAX_MOVES:
		return false
	moves.append(move)
	return true


## Forget the move in `slot` and learn `move` in its place.
func replace_move(slot: int, move: Move) -> void:
	if slot >= 0 and slot < moves.size() and move != null and not knows(move):
		moves[slot] = move


func _grow(cfg: XpConfig) -> Dictionary:
	var g: Dictionary = {
		"hp": cfg.roll_gain(data.hp, cfg.hp_growth),
		"attack": cfg.roll_gain(data.attack, cfg.attack_growth),
		"defense": cfg.roll_gain(data.defense, cfg.defense_growth),
		"speed": cfg.roll_gain(data.speed, cfg.speed_growth),
	}
	stat_hp += g["hp"]
	stat_attack += g["attack"]
	stat_defense += g["defense"]
	stat_speed += g["speed"]
	return g


# --- Save data ---

## Plain-data form for the save file. Creature and move data are stored by
## resource path so the .tres files stay the single source of truth.
func to_dict() -> Dictionary:
	return {
		"resource": data.resource_path if data != null else "",
		"level": level,
		"xp": xp,
		"current_hp": current_hp,
		"stats": {"hp": stat_hp, "attack": stat_attack, "defense": stat_defense, "speed": stat_speed},
		"moves": moves.map(func(m: Move) -> String: return m.resource_path),
	}


## Rebuild from to_dict() output. Returns null if the creature resource is
## missing, so one bad entry doesn't break the whole save. Missing or invalid
## fields fall back to what create() would roll.
static func from_dict(d: Dictionary) -> CreatureInstance:
	var path: String = str(d.get("resource", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("Save: skipping creature with missing resource '%s'" % path)
		return null
	var res: Creature = load(path) as Creature
	if res == null:
		push_warning("Save: '%s' is not a Creature resource" % path)
		return null
	var inst := CreatureInstance.create(res, maxi(1, int(d.get("level", 1))))
	var stats: Variant = d.get("stats")
	if stats is Dictionary:
		inst.stat_hp = maxi(1, int(stats.get("hp", inst.stat_hp)))
		inst.stat_attack = maxi(1, int(stats.get("attack", inst.stat_attack)))
		inst.stat_defense = maxi(1, int(stats.get("defense", inst.stat_defense)))
		inst.stat_speed = maxi(1, int(stats.get("speed", inst.stat_speed)))
	var saved_moves: Variant = d.get("moves")
	if saved_moves is Array:
		var list: Array[Move] = []
		for p in saved_moves:
			var m: Move = load(str(p)) as Move if ResourceLoader.exists(str(p)) else null
			if m != null and not m in list and list.size() < MAX_MOVES:
				list.append(m)
		if not list.is_empty():
			inst.moves = list
	if d.has("xp"):
		var cfg: XpConfig = XpConfig.get_default()
		var top: int = cfg.total_xp_for(inst.level) if inst.is_max_level() else cfg.total_xp_for(inst.level + 1) - 1
		inst.xp = clampi(int(d["xp"]), cfg.total_xp_for(inst.level), top)
	inst.current_hp = clampi(int(d.get("current_hp", inst.max_hp())), 0, inst.max_hp())
	return inst
