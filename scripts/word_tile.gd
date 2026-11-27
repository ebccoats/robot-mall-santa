@tool
extends Node

@onready var _label: Label = $Label

@export var label_text: String = "Label text":
	set(value):
		label_text = value
		_update_label()

@export var tile_type: TileType

enum TileType {
	TIME,
	PERSON,
	OBJECT,
	}

func _ready() -> void:
	_update_label()

func _update_label() -> void:
	var target_label := _label if _label != null else get_node_or_null("PanelContainer/Label") as Label
	if target_label != null:
		target_label.text = label_text
