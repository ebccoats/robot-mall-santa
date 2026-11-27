extends Area2D

var item: Control = null
var drop_fn: Callable
var draggable: Node


func _ready() -> void:
	area_entered.connect(_goal_area_entered)
	area_exited.connect(_goal_area_exited)

func _goal_area_entered(area: Area2D) -> void:
	item = area.get_parent()
	draggable = item.get_node_or_null("Draggable")
	drop_fn = func(_item): print("item dropped ", item.name)
	draggable.dropped.connect(drop_fn)


func _goal_area_exited(_area: Area2D) -> void:
	if draggable != null:
		draggable.dropped.disconnect(drop_fn)
