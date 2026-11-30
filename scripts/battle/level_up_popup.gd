extends Control
class_name LevelUpPopup
## Battle popup shown when a creature levels up: the new level and each stat
## with its gain. Closes on a tap, click or accept key, or by itself after
## AUTO_CLOSE seconds so battles never stall on it.

signal closed

const AUTO_CLOSE: float = 3.0
const STATS: Array[Array] = [["HP", "hp"], ["Attack", "attack"], ["Defense", "defense"], ["Speed", "speed"]]

var _open: bool = false
var _token: int = 0  ## stops an old popup's auto-close timer closing a newer one

@onready var _title: Label = %Title
@onready var _grid: GridContainer = %StatGrid
@onready var _healed: Label = %Healed


func _ready() -> void:
	hide()


## Show the gains from CreatureInstance.level_up() and wait until closed.
func present(creature: CreatureInstance, gains: Dictionary) -> void:
	_title.text = "%s grew to Lv %d!" % [creature.display_name(), creature.level]
	for child in _grid.get_children():
		child.queue_free()
	var totals: Dictionary = {"hp": creature.max_hp(), "attack": creature.attack(),
		"defense": creature.defense(), "speed": creature.speed()}
	for row in STATS:
		_add_cell(row[0], HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
		_add_cell(str(totals[row[1]]), HORIZONTAL_ALIGNMENT_RIGHT, Color.WHITE)
		_add_cell("+%d" % gains.get(row[1], 0), HORIZONTAL_ALIGNMENT_RIGHT, Color(0.55, 0.95, 0.55))
	_healed.text = "Recovered %d HP" % gains.get("healed", 0)
	_open = true
	_token += 1
	var token: int = _token
	show()
	get_tree().create_timer(AUTO_CLOSE, true).timeout.connect(func() -> void:
		if token == _token:
			close())
	await closed


func close() -> void:
	if not _open:
		return
	_open = false
	hide()
	closed.emit()


func _gui_input(event: InputEvent) -> void:
	if _open and _is_press(event):
		accept_event()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if _open and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		close()


func _is_press(event: InputEvent) -> bool:
	return (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed


func _add_cell(text: String, align: HorizontalAlignment, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", color)
	_grid.add_child(l)
