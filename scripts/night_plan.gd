class_name NightPlan
extends RefCounted
## What the next night on the beach will be, kept across the scene reload that
## starts it: which beach and clutch (a seed), how hard, and what people have
## done to protect the beach.

## -1 for a new beach and clutch.
static var seed_value := -1
static var difficulty: int = Difficulty.Level.NORMAL
## The four things anyone can do: the shore lights switched off, holes filled
## and sand castles flattened (and no tyre ruts), litter and fishing line taken
## away, and visitors who watch from a distance with their torches off.
static var lights_off := false
static var flat := false
static var clean := false
static var careful := false


static func is_protected() -> bool:
	return lights_off or flat or clean or careful


## A new, unprotected night at the difficulty in the settings.
static func new_beach() -> void:
	seed_value = -1
	difficulty = Settings.difficulty
	lights_off = false
	flat = false
	clean = false
	careful = false


## The beach of the remembered first night again, with these protections.
static func protect(p_lights_off: bool, p_flat: bool, p_clean: bool, p_careful: bool) -> void:
	seed_value = Settings.first_night.get("seed", -1)
	difficulty = Settings.first_night.get("difficulty", Settings.difficulty)
	lights_off = p_lights_off
	flat = p_flat
	clean = p_clean
	careful = p_careful
