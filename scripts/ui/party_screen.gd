extends Control
## Simple party viewer. Lists each party creature's name, level, element, HP
## and an XP bar toward the next level, plus a count of any creatures resting
## in the Albularyo's Hut (storage).

signal closed

const XP_COLOR: Color = Color(0.35, 0.65, 0.95)

@onready var _list: VBoxContainer = %List
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	_close_button.pressed.connect(close)
	hide()


func open() -> void:
	_populate()
	show()


func close() -> void:
	hide()
	closed.emit()


func _populate() -> void:
	for child in _list.get_children():
		child.queue_free()

	for inst in GameState.party:
		var row := VBoxContainer.new()
		var info := Label.new()
		info.add_theme_font_size_override("font_size", 28)
		info.text = "%s    Lv %d    %s    HP %d/%d" % [
			inst.display_name(), inst.level,
			GameTypes.element_name(inst.data.element_type),
			inst.current_hp, inst.max_hp()]
		row.add_child(info)
		row.add_child(_xp_row(inst))
		_list.add_child(row)

	if GameState.party.is_empty():
		var empty := Label.new()
		empty.text = "No creatures yet."
		_list.add_child(empty)

	if GameState.storage.size() > 0:
		var stored := Label.new()
		stored.add_theme_font_size_override("font_size", 22)
		stored.text = "Albularyo's Hut: %d resting" % GameState.storage.size()
		_list.add_child(stored)


## "XP [=====-----] 30 / 91" (or MAX) for one creature.
func _xp_row(inst: CreatureInstance) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var tag := Label.new()
	tag.text = "XP"
	tag.add_theme_font_size_override("font_size", 18)
	tag.add_theme_color_override("font_color", XP_COLOR.lightened(0.3))
	row.add_child(tag)
	var bar := ProgressBar.new()
	bar.name = "XPBar"
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", _box(Color(0, 0, 0, 0.45)))
	bar.add_theme_stylebox_override("fill", _box(XP_COLOR))
	var p: Vector2i = inst.xp_progress()
	bar.max_value = p.y
	bar.value = p.x
	row.add_child(bar)
	var amount := Label.new()
	amount.text = "MAX" if inst.is_max_level() else "%d / %d" % [p.x, p.y]
	amount.add_theme_font_size_override("font_size", 18)
	row.add_child(amount)
	return row


func _box(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(3)
	return s
