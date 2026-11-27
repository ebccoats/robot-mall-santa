class_name Draggable
extends Node 


var _target: Control
var _mouse_in: bool = false
var _is_dragging: bool = false
var _mouse_local: Vector2 = Vector2.ZERO

signal dropped(item: Control)

func _ready() -> void:
	_target = get_parent() as Control
	if _target != null:
		_target.mouse_entered.connect(_on_mouse_entered)
		_target.mouse_exited.connect(_on_mouse_exited)

func _physics_process(delta: float) -> void:
	if _target != null:
		drag_logic(delta)


func drag_logic(delta: float) -> void:
	if (_mouse_in or _is_dragging):
		if (Mousebrain.node_being_dragged == null or Mousebrain.node_being_dragged == _target):
			if Input.is_action_just_pressed("click"):
				_mouse_local = _target.get_local_mouse_position()
			if Input.is_action_pressed("click"):
				_target.global_position = lerp(_target.global_position, _target.get_global_mouse_position() - _mouse_local, 30.0 * delta)
				_is_dragging = true
				Mousebrain.node_being_dragged = _target
			else:
				_is_dragging = false
				if Mousebrain.node_being_dragged == _target:
					dropped.emit(_target)
					Mousebrain.node_being_dragged = null

func _on_mouse_entered() -> void:
	_mouse_in = true

func _on_mouse_exited() -> void:
	_mouse_in = false
