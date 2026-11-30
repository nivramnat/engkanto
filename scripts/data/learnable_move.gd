class_name LearnableMove
extends Resource
## One row of a Creature's learnset: the move it can learn and the level it
## becomes available at.

@export var move: Move
@export_range(1, 100) var level: int = 1
