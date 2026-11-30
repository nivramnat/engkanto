class_name Creature
extends Resource
## A catchable engkanto. Data only — spawning, battle, and capture logic read
## from this resource but live in their own systems.

@export var name: String = ""
@export var folklore_origin: String = ""
@export var element_type: GameTypes.Element = GameTypes.Element.NEUTRAL

@export_group("Base Stats")
@export var hp: int = 1
@export var attack: int = 1
@export var defense: int = 1
@export var speed: int = 1

@export_group("Gameplay")
@export var moves: Array[Move] = []  ## known from level 1
## Moves picked up on leveling. Each creature knows at most 4; past that the
## player chooses one to forget (or skips the new move).
@export var learnable_moves: Array[LearnableMove] = []
@export_range(1, 255) var catch_rate: int = 100  ## higher = easier to bind
@export var spawn_time: GameTypes.SpawnTime = GameTypes.SpawnTime.BOTH

@export_group("Visuals")
@export var model_scene: PackedScene  ## a CreatureModel scene (res://scenes/creatures/), shown in the overworld and battle

@export_group("Lore")
@export_multiline var lore_text: String = ""
