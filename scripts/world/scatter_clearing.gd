extends Node3D
## Keeps an open area in the streamed scenery (ChunkScatter reads every node in
## "scatter_clear" and its clear_radius).

@export var clear_radius: float = 18.0


func _ready() -> void:
	add_to_group("scatter_clear")
