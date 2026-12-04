# this script from GodoitRight.dev
class_name BreakpointsSchema extends Node

enum Breakpoint { SM, MD, LG, XL, XXL }


# Thresholds based on Tailwind CSS documentation:
# https://tailwindcss.com/docs/responsive-design
const BREAKPOINTS: Dictionary = {
	Breakpoint.SM: 640,
	Breakpoint.MD: 768,
	Breakpoint.LG: 1024,
	Breakpoint.XL: 1280,
	Breakpoint.XXL: 1536,
}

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



