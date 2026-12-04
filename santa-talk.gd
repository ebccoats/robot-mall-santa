# extends TextureRect
extends Sprite3D

@onready var mouth_open: Texture2D = preload("res://assets/santa-mouthopen.png")
@onready var mouth_closed: Texture2D = preload("res://assets/santa-mouthshut.png")

var _talking := false
var _mouth_open := false
var _flap_timer := 0.0
var FLAP_TIME := 0.12

func _ready() -> void:
	texture = mouth_closed
	DialogueManager.talking_changed.connect(_on_talking_changed)

func _process(delta: float) -> void:
	if not _talking:
		return

	_flap_timer += delta
	if _flap_timer < FLAP_TIME:
		return
	_flap_timer = 0.0
	_mouth_open = not _mouth_open
	texture = mouth_open if _mouth_open else mouth_closed

func _on_talking_changed(is_talking: bool) -> void:
	_talking = is_talking
	_flap_timer = 0.0
	if not is_talking:
		_mouth_open = false
		texture = mouth_closed

