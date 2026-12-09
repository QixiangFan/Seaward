class_name Difficulty
extends RefCounted
## How hard a night is. Only the player's own hatchling and the length of the
## night change: the siblings, the lights and the predators' habits stay as they
## are, so the night's numbers still tell the true story.

enum Level { EASY, NORMAL, HARD }

## Per level: stamina the player's hatchling spends (×), how strongly light
## pulls it (×), how fast a predator goes for it (×), and how long the night
## lasts until dawn and sunrise (×). A longer night spares a few slow siblings
## too (tools/sim_clutch.gd: about 22% reach the sea instead of 16% with the
## lights on); a shorter one would cost them far more (about 7% at ×0.92), so
## hard keeps the normal night.
const STAMINA: Array[float] = [0.7, 1.0, 1.3]
const LIGHT_PULL: Array[float] = [0.6, 1.0, 1.25]
const CHASE: Array[float] = [0.8, 1.0, 1.15]
const NIGHT: Array[float] = [1.3, 1.0, 1.0]
## Translation keys of the levels' names.
const NAMES: Array[String] = ["DIFFICULTY_EASY", "DIFFICULTY_NORMAL", "DIFFICULTY_HARD"]


## Makes [param h] the player's hatchling at [param level].
static func apply_to(h: Hatchling, level: int) -> void:
	h.stamina_cost = STAMINA[level]
	h.light_bias = LIGHT_PULL[level]
	h.chase_factor = CHASE[level]
	h.vigor = 1.0
