# component base class for any UI component that needs to resize
class_name UIUpdater extends Node

func _ready() -> void:
	UiRules.breakpoint_changed.connect(_on_breakpoint_changed)
	_update_gui_bp(UiRules.current_breakpoint)


func _on_breakpoint_changed(new_breakpoint: BreakpointsSchema.Breakpoint) -> void:
	_update_gui_bp(new_breakpoint)


func _update_gui_bp(new_breakpoint: BreakpointsSchema.Breakpoint) -> void:
	pass

