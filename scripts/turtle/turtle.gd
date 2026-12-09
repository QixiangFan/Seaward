class_name Turtle
extends Node3D
## Shows the hatchling the player is right now, close up: its model, pose and the
## scrape of each stroke. The hatchling itself lives in the [Clutch]; when the
## player's hatchling is lost, this node moves on to the sibling they take over.

const SCRAPE := preload("res://audio/sand_scrape.res")

var hatchling: Hatchling
var _scrape: AudioStreamPlayer
var _last_stroke := 0

@onready var model: TurtleModel = $Model


func _ready() -> void:
	_scrape = AudioStreamPlayer.new()
	_scrape.stream = SCRAPE
	_scrape.volume_db = -16.0
	_scrape.bus = SoundScape.WORLD_BUS
	add_child(_scrape)
	visible = false


func follow(h: Hatchling) -> void:
	hatchling = h
	_last_stroke = int(h.stroke)
	_update()


func heading() -> float:
	return hatchling.heading if hatchling != null else 0.0


## True while the hatchling is in the water (swimming the surf or past it).
func is_wet() -> bool:
	return hatchling != null and (hatchling.state == Hatchling.State.SWIMMING or hatchling.state == Hatchling.State.IN_SEA)


## True while a wave is rolling the hatchling over.
func is_tumbling() -> bool:
	return hatchling != null and hatchling.tumble > 0.0


func _process(_delta: float) -> void:
	_update()


func _update() -> void:
	if hatchling == null:
		visible = false
		return
	var h := hatchling
	visible = h.is_visible()
	transform = h.transform()
	var mode := TurtleModel.Mode.SWIM if h.state == Hatchling.State.SWIMMING or h.state == Hatchling.State.IN_SEA \
			else (TurtleModel.Mode.REST if h.tired else TurtleModel.Mode.CRAWL)
	model.animate(mode, h.stroke, h.effort, h.swim_phase)
	if h.is_crawling() and h.effort > 0.5 and int(h.stroke) != _last_stroke:
		_last_stroke = int(h.stroke)
		_scrape.pitch_scale = randf_range(0.85, 1.2)
		_scrape.play()
