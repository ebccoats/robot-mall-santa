# Register UIRules as an autoload(singleton) in Godot project settings.
class_name UIRules extends Node

signal breakpoint_changed(new_breakpoint: BreakpointsSchema.Breakpoint)


var current_breakpoint: BreakpointsSchema.Breakpoint

static func get_current_breakpoint(screen_size: Vector2) -> BreakpointsSchema.Breakpoint:
	var width: float = screen_size.x

	# Extract and sort breakpoint keys from largest threshold to smallest
	var sorted_keys: Array = BreakpointsSchema.BREAKPOINTS.keys()
	sorted_keys.sort_custom(func(a, b): return BreakpointsSchema.BREAKPOINTS[a] > BreakpointsSchema.BREAKPOINTS[b])

	# return the first (largest) breakpoint threshold the screen satisfies
	for bp in sorted_keys:
		if width >= BreakpointsSchema.BREAKPOINTS[bp]:
			return bp

	# fallback to the smallest breakpoint if under all defined thresholds
	return sorted_keys.back()


func _ready() -> void:
	current_breakpoint = get_current_breakpoint(get_viewport().size)
	get_tree().root.size_changed.connect(_on_viewport_size_changed)


func _on_viewport_size_changed() -> void:
	var new_size: Vector2 = Vector2(DisplayServer.window_get_size())

	var scale_factor = DisplayServer.screen_get_scale()
	var real_size: Vector2 = new_size / scale_factor

	var new_bp = get_current_breakpoint(real_size)
	if new_bp != current_breakpoint:
		current_breakpoint = new_bp
		breakpoint_changed.emit(current_breakpoint)

