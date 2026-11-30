extends Control
class_name MoveLearnPanel
## Asks which known move to forget when a creature with 4 moves can learn a
## new one, or lets the player skip it. Big buttons so it works on touch.

signal chosen(slot: int)  ## 0-3 = forget the move in that slot; -1 = don't learn

@onready var _prompt: Label = %Prompt
@onready var _skip_button: Button = %SkipButton

var _slot_buttons: Array[Button] = []


func _ready() -> void:
	_slot_buttons = [%Slot0, %Slot1, %Slot2, %Slot3]
	for i in _slot_buttons.size():
		_slot_buttons[i].pressed.connect(_choose.bind(i))
	_skip_button.pressed.connect(_choose.bind(-1))
	hide()


## Show the choice and wait for it. Returns the slot to replace, or -1 to skip.
func ask(creature: CreatureInstance, new_move: Move) -> int:
	_prompt.text = "%s wants to learn %s (%s).\nForget a move to make room?" % [
		creature.display_name(), _describe(new_move), GameTypes.element_name(new_move.element_type)]
	for i in _slot_buttons.size():
		var b: Button = _slot_buttons[i]
		var m: Move = creature.moves[i] if i < creature.moves.size() else null
		b.visible = m != null
		if m != null:
			b.text = "Forget %s\n%s  ·  Power %d" % [m.name, GameTypes.element_name(m.element_type), m.power]
	_skip_button.text = "Don't learn %s" % new_move.name
	show()
	var slot: int = await chosen
	hide()
	return slot


func _describe(m: Move) -> String:
	return "%s, Power %d" % [m.name, m.power]


func _choose(slot: int) -> void:
	if visible:
		chosen.emit(slot)
