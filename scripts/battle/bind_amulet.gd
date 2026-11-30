extends ColorRect
class_name BindAmulet
## The anting-anting thrown during a bind attempt: shakes and glows once per
## shake, then hides. Hidden until played.


func _ready() -> void:
	hide()


func play(shakes: int) -> void:
	pivot_offset = size * 0.5
	rotation = 0.0
	show()
	for i in shakes:
		var t := create_tween()
		# Shake...
		t.tween_property(self, "rotation", deg_to_rad(18.0), 0.08)
		t.tween_property(self, "rotation", deg_to_rad(-18.0), 0.16)
		t.tween_property(self, "rotation", 0.0, 0.08)
		# ...while glowing (runs alongside the shake).
		t.parallel().tween_property(self, "modulate", Color(1.4, 1.3, 0.7), 0.16)
		t.parallel().tween_property(self, "modulate", Color(1.0, 1.0, 1.0), 0.16).set_delay(0.16)
		await t.finished
		await get_tree().create_timer(0.12, true).timeout
	hide()
	rotation = 0.0
