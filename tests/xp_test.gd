extends Node
## XP and leveling test, run as two processes so the save really reloads:
##   godot_console --path . res://tests/xp_test.tscn -- --phase=save
##   godot_console --path . res://tests/xp_test.tscn -- --phase=load
## Phase 1 checks the curve/rewards/biome levels, then plays real battles: a
## win that levels up and learns a 3rd move, a win at 4 moves that replaces one
## via the panel, one that skips, and a bind for the smaller reward. Then saves.
## Phase 2 loads that save in a fresh process and migrates a v1 save.
## Uses its own save files; the player's real save is never touched.

const SAVE: String = "user://test_xp_save.json"
const EXPECTED: String = "user://test_xp_expected.json"
const DUWENDE: String = "res://data/creatures/duwende.tres"
const KAPRE: String = "res://data/creatures/kapre.tres"
const PEBBLE: String = "res://data/moves/pebble_barrage.tres"
const EARTHEN_FIST: String = "res://data/moves/earthen_fist.tres"
const HEX_MUTTER: String = "res://data/moves/hex_mutter.tres"

var _failures: int = 0
var _cfg: XpConfig


func _ready() -> void:
	SaveManager.save_path = SAVE
	_cfg = XpConfig.get_default()
	var phase: String = "save"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--phase="):
			phase = a.trim_prefix("--phase=")
	(_phase_save if phase == "save" else _phase_load).call_deferred()


# --- Phase 1 ---

func _phase_save() -> void:
	SaveManager.delete_save()
	_check_curve_and_rewards()
	_check_biome_levels()
	var duwende: Creature = load(DUWENDE)

	print("--- level up + learn into a free slot ---")
	var a := CreatureInstance.create(duwende, 6)
	a.xp = _cfg.total_xp_for(7) - 1
	var before: Dictionary = a.to_dict()["stats"]
	a.current_hp = a.max_hp() - 10
	var hp_before: int = a.current_hp
	var wild := CreatureInstance.create(duwende, 6)
	var battle: Node = await _start(a, wild)
	_win(battle)
	var popup_seen: bool = await _wait(func() -> bool: return battle._level_up_popup.visible, 15.0)
	_check(popup_seen, "level-up popup shown in battle")
	if popup_seen:
		_check(battle._level_up_popup.get_node("%Title").text == "Duwende grew to Lv 7!", "popup names the new level")
		_check(int(battle._player_xp.value) == 0, "XP bar reset for the new level")
		battle._level_up_popup.close()  # same as a tap
	await _closed()
	_check(a.level == 7, "Lv 6 -> 7 (level %d)" % a.level)
	_check(a.xp == _cfg.total_xp_for(7) - 1 + _cfg.reward(wild, false), "got the full defeat reward")
	var after: Dictionary = a.to_dict()["stats"]
	_check(before.keys().all(func(k: String) -> bool: return after[k] > before[k]), "every stat grew (%s -> %s)" % [before, after])
	_check(a.current_hp > hp_before, "level up restored some HP (%d -> %d)" % [hp_before, a.current_hp])
	_check(a.moves.size() == 3 and a.moves[2].resource_path == PEBBLE, "learned Pebble Barrage into slot 3")

	print("--- learn at 4 moves: replace ---")
	var b := CreatureInstance.create(duwende, 13)
	_check(b.moves.size() == 4, "Lv 13 Duwende already knows 4 moves")
	b.xp = _cfg.total_xp_for(14) - 1
	battle = await _start(b, CreatureInstance.create(duwende, 6))
	_win(battle)
	var panel: MoveLearnPanel = battle._move_learn
	_check(await _dismiss_popup_then_wait_panel(battle), "forget-a-move panel shown")
	var slot1: Button = panel.get_node("%Slot1")
	_check(slot1.custom_minimum_size.y >= 100 and panel.get_node("%SkipButton").custom_minimum_size.y >= 100, "panel buttons are touch-sized")
	_check(slot1.text.contains("Hex Mutter"), "slot 2 offers Hex Mutter (%s)" % slot1.text)
	slot1.pressed.emit()
	await _closed()
	_check(b.level == 14 and b.moves.size() == 4, "still 4 moves at Lv 14")
	_check(b.moves[1].resource_path == EARTHEN_FIST and not b.moves.any(func(m: Move) -> bool: return m.resource_path == HEX_MUTTER),
		"Earthen Fist replaced Hex Mutter")

	print("--- learn at 4 moves: skip ---")
	var c := CreatureInstance.create(duwende, 13)
	c.xp = _cfg.total_xp_for(14) - 1
	var moves_before: Array = c.to_dict()["moves"]
	battle = await _start(c, CreatureInstance.create(duwende, 6))
	_win(battle)
	_check(await _dismiss_popup_then_wait_panel(battle), "panel shown again")
	panel = battle._move_learn
	panel.get_node("%SkipButton").pressed.emit()
	await _closed()
	_check(c.level == 14 and c.to_dict()["moves"] == moves_before, "skipping keeps the old moves")

	print("--- bind gives the smaller reward ---")
	var d := CreatureInstance.create(duwende, 8)
	var target := CreatureInstance.create(load(KAPRE), 9)
	target.rarity = SpawnEntry.Rarity.RARE
	var xp_before: int = d.xp
	battle = await _start(d, target)
	var data: Creature = battle.wild.data.duplicate()
	data.catch_rate = 255
	battle.wild.data = data
	battle.wild.current_hp = 0
	battle._on_bind_pressed()
	await _closed()
	_check(d.xp - xp_before == _cfg.reward(target, true), "bind XP = %d (rare Lv 9 x catch factor)" % (d.xp - xp_before))
	_check(_cfg.reward(target, true) < _cfg.reward(target, false), "binding gives less than defeating")

	# Save the leveled creatures (the bound Kapre is in the party too).
	GameState.party.assign([a, b, c, d])
	_check(SaveManager.save_game(), "saved")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	_check(int(parsed["version"]) == 2, "save is version 2")
	var first: Dictionary = parsed["game"]["party"][0]
	_check(first.has("xp") and first.has("stats") and first.has("moves"), "creatures save xp, stats and moves")
	_write_json(EXPECTED, GameState.to_dict())
	_finish()


func _check_curve_and_rewards() -> void:
	_check(_cfg.total_xp_for(1) == 0 and _cfg.total_xp_for(5) == 125, "curve: Lv1 = 0, Lv5 = 125")
	var gap_early: int = _cfg.total_xp_for(6) - _cfg.total_xp_for(5)
	var gap_late: int = _cfg.total_xp_for(21) - _cfg.total_xp_for(20)
	_check(gap_early < 100 and gap_late > 10 * gap_early, "early levels quick (%d), later slow (%d)" % [gap_early, gap_late])
	var w := CreatureInstance.create(load(DUWENDE), 6)
	_check(_cfg.reward(w, false) == 60, "Lv 6 common reward = 60")
	w.rarity = SpawnEntry.Rarity.RARE
	_check(_cfg.reward(w, false) == 150 and _cfg.reward(w, true) == 75, "rare x2.5, bind half")
	var m := CreatureInstance.create(load(DUWENDE), 2)
	m.add_xp(_cfg.total_xp_for(10) - m.xp)
	var levels: int = 0
	while m.can_level_up():
		m.level_up()
		levels += 1
	_check(m.level == 10 and levels == 8, "one big XP gain levels 2 -> 10 step by step")
	var top := CreatureInstance.create(load(DUWENDE), _cfg.max_level)
	top.add_xp(5000)
	_check(not top.can_level_up() and top.xp == _cfg.total_xp_for(_cfg.max_level), "no XP past max level")


func _check_biome_levels() -> void:
	var sc: SpawnConfig = load("res://data/spawn/spawn_config.tres")
	var want: Dictionary = {BiomeMap.Biome.LOWLANDS: Vector2i(2, 6), BiomeMap.Biome.COAST: Vector2i(5, 10),
		BiomeMap.Biome.FOREST: Vector2i(8, 14), BiomeMap.Biome.MYSTIC: Vector2i(12, 18)}
	for biome: int in want:
		var lo: int = 99
		var hi: int = 0
		for i in 400:
			var lv: int = sc.roll_level(biome)
			lo = mini(lo, lv)
			hi = maxi(hi, lv)
		_check(Vector2i(lo, hi) == want[biome], "%s wild levels %d-%d" % [BiomeMap.NAMES[biome], lo, hi])


# --- Phase 2 ---

func _phase_load() -> void:
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED))
	_check(SaveManager.load_game(), "v2 save loads")
	_check(_norm(GameState.to_dict()) == _norm(expected), "level, xp, stats, moves and HP restored exactly")
	_check(GameState.party[1].moves[1].resource_path == EARTHEN_FIST, "replaced move survived the reload")

	print("--- v1 save migrates ---")
	_write_json(SAVE, {"version": 1, "game": {
		"party": [{"resource": DUWENDE, "level": 12, "current_hp": 70}],
		"storage": [{"resource": KAPRE, "level": 7, "current_hp": 30}],
		"inventory": {"anting-anting": 3}}})
	_check(SaveManager.load_game(), "v1 save loads")
	var old: CreatureInstance = GameState.party[0]
	var res: Creature = load(DUWENDE)
	_check(old.level == 12 and old.current_hp == 70, "level and HP kept")
	_check(old.max_hp() == res.hp + 36 and old.attack() == res.attack + 24 and old.speed() == res.speed + 12,
		"stats kept from the v1 formula")
	_check(old.xp == _cfg.total_xp_for(12), "XP starts at the beginning of Lv 12")
	var names: Array = old.moves.map(func(mv: Move) -> String: return mv.name)
	_check(names == ["Stone Toss", "Hex Mutter", "Pebble Barrage", "Anthill Curse"], "moves learned up to Lv 12 (%s)" % [names])
	_check(GameState.storage[0].xp == _cfg.total_xp_for(7) and GameState.item_count("anting-anting") == 3, "storage and inventory migrated")
	SaveManager.save_game()
	_check(int(JSON.parse_string(FileAccess.get_file_as_string(SAVE))["version"]) == 2, "re-saved as version 2")

	for f in [SAVE, EXPECTED]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	_finish()


# --- Helpers ---

func _start(fighter: CreatureInstance, wild: CreatureInstance) -> Node:
	GameState.party.assign([fighter])
	_check(GameState.start_battle(wild), "battle started")
	var battle: Node = null
	for i in 60:
		for n in get_tree().root.get_children():
			if n.has_signal("finished") and n.has_method("setup"):
				battle = n
		if battle != null:
			break
		await get_tree().process_frame
	await _wait(func() -> bool: return battle._action_menu.visible, 10.0)
	return battle


func _win(battle: Node) -> void:
	battle.wild.current_hp = 1
	battle._on_fight_pressed()
	battle._on_move_pressed(0)  # Stone Toss, 100% accuracy


func _dismiss_popup_then_wait_panel(battle: Node) -> bool:
	if await _wait(func() -> bool: return battle._level_up_popup.visible, 15.0):
		battle._level_up_popup.close()
	return await _wait(func() -> bool: return battle._move_learn.visible, 10.0)


func _closed() -> void:
	var ok: bool = await _wait(func() -> bool: return not GameState.is_in_battle(), 20.0)
	_check(ok, "battle closed")


func _wait(cond: Callable, timeout: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


## JSON round-trip with sorted keys, so ints vs floats and key order don't matter.
func _norm(v: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)), "", true)


func _write_json(path: String, d: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "\t"))
	f.close()


func _check(ok: bool, what: String) -> void:
	if ok:
		print("  ok   ", what)
	else:
		_failures += 1
		push_error("FAIL: " + what)


func _finish() -> void:
	print("RESULT: %s (%d failure(s))" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures > 0 else 0)
