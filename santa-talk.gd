extends Node2D

@export var flap_time := 0.12

@onready var mouth_open: Sprite2D = $head/mouthopen
@onready var mouth_closed: Sprite2D = $head/mouthshut

var _talking := false
var _mouth_open := false
var _flap_timer := 0.0


func _ready() -> void:
	_set_mouth_open(false)
	DialogueManager.talking_changed.connect(_on_talking_changed)


func _process(delta: float) -> void:
	if not _talking:
		return

	_flap_timer += delta
	if _flap_timer < flap_time:
		return
	_flap_timer = 0.0
	_set_mouth_open(not _mouth_open)


func _on_talking_changed(is_talking: bool) -> void:
	_talking = is_talking
	_flap_timer = 0.0
	_set_mouth_open(is_talking)


func _set_mouth_open(is_open: bool) -> void:
	_mouth_open = is_open
	mouth_open.visible = is_open
	mouth_closed.visible = not is_open

