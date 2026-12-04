extends UIUpdater

@onready var burger_menu = $BurgerMenu
@onready var top_bar = $TopBar

func _update_gui_bp(new_breakpoint: BreakpointsSchema.Breakpoint) -> void:
	match new_breakpoint:
		BreakpointsSchema.Breakpoint.SM:
			top_bar.visible = false
			burger_menu.visible = true
		_:
			top_bar.visible = true
			burger_menu.visible = false
